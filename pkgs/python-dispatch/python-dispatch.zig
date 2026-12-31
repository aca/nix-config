// python dispatcher: venv > uv project > user venv > uv-managed python. no libc, no alloc, raw syscalls.
// "@uv@" is substituted at build time with a nix store path.
// see python.nix for the full design notes.
const std = @import("std");
const linux = std.os.linux;

const uv_bin = "@uv@";
const uv_pref = "UV_PYTHON_PREFERENCE=only-managed";
const max_path = 4096;
const max_argv = 4096;
const max_envp = 4096;

var g_args: []const [*:0]const u8 = undefined;
var g_env: [:null]const ?[*:0]const u8 = undefined;
var cand: [max_path + 32]u8 = undefined;

fn joinZ(dir: []const u8, suffix: []const u8) ?[:0]const u8 {
    const n = dir.len + suffix.len;
    if (n + 1 > cand.len) return null;
    @memcpy(cand[0..dir.len], dir);
    @memcpy(cand[dir.len..][0..suffix.len], suffix);
    cand[n] = 0;
    return cand[0..n :0];
}

fn exists(path: [:0]const u8, mode: u32) bool {
    return linux.access(path, mode) == 0;
}

fn die(msg: []const u8) u8 {
    _ = linux.write(2, msg.ptr, msg.len);
    return 127;
}

fn execPython(path: [*:0]const u8) u8 {
    // argv[0] = real interpreter path, so sys.executable never points at the dispatcher
    if (g_args.len + 2 > max_argv) return die("python-dispatch: too many arguments\n");
    var argv: [max_argv]?[*:0]const u8 = undefined;
    argv[0] = path;
    for (g_args[1..], 1..) |a, i| argv[i] = a;
    argv[g_args.len] = null;

    _ = linux.execve(path, @ptrCast(&argv), g_env.ptr);
    return die("python-dispatch: exec failed\n");
}

// dir = uv project root, or null for `uv run --no-project` (no project found)
fn execUvRun(dir: ?[]const u8) u8 {
    var dirz: [max_path]u8 = undefined;

    if (g_args.len + 6 > max_argv) return die("python-dispatch: too many arguments\n");
    var argv: [max_argv]?[*:0]const u8 = undefined;
    argv[0] = uv_bin;
    argv[1] = "run";
    var k: usize = 3;
    if (dir) |d| {
        @memcpy(dirz[0..d.len], d);
        dirz[d.len] = 0;
        argv[2] = "--project";
        argv[3] = dirz[0..d.len :0].ptr;
        k = 4;
    } else {
        argv[2] = "--no-project";
    }
    argv[k] = "python";
    for (g_args[1..], k + 1..) |a, i| argv[i] = a;
    argv[g_args.len + k] = null;

    if (g_env.len + 2 > max_envp) return die("python-dispatch: environment too large\n");
    var envp: [max_envp]?[*:0]const u8 = undefined;
    var n: usize = 0;
    for (g_env) |e| {
        const entry = e.?;
        if (std.mem.startsWith(u8, std.mem.span(entry), "UV_PYTHON_PREFERENCE=")) continue;
        envp[n] = entry;
        n += 1;
    }
    envp[n] = uv_pref;
    envp[n + 1] = null;

    _ = linux.execve(uv_bin, @ptrCast(&argv), @ptrCast(&envp));
    return die("python-dispatch: exec uv failed\n");
}

pub fn main(init: std.process.Init.Minimal) u8 {
    g_args = init.args.vector;
    g_env = init.environ.block.slice;

    if (init.environ.getPosix("VIRTUAL_ENV")) |venv| {
        if (venv.len > 0) {
            if (joinZ(venv, "/bin/python")) |p| {
                if (exists(p, linux.X_OK)) return execPython(p);
            }
        }
    }

    var dir_buf: [max_path]u8 = undefined;
    const rc = linux.getcwd(&dir_buf, dir_buf.len);
    if (rc >= 2 and rc <= dir_buf.len) {
        var len = rc - 1; // getcwd length includes the terminating NUL
        while (len > 1) {
            const dir = dir_buf[0..len];
            const found = blk: {
                if (joinZ(dir, "/uv.lock")) |p| {
                    if (exists(p, linux.F_OK)) break :blk true;
                }
                if (joinZ(dir, "/pyproject.toml")) |p| {
                    if (exists(p, linux.F_OK)) break :blk true;
                }
                break :blk false;
            };
            if (found) {
                if (joinZ(dir, "/.venv/bin/python")) |p| {
                    if (exists(p, linux.X_OK)) return execPython(p);
                }
                return execUvRun(dir);
            }
            while (len > 0 and dir_buf[len - 1] != '/') len -= 1;
            if (len > 0) len -= 1;
        }
    }

    // user-level venv managed by the `pip` wrapper (python.nix)
    if (init.environ.getPosix("HOME")) |home| {
        if (joinZ(home, "/.local/share/python-user/bin/python")) |p| {
            if (exists(p, linux.X_OK)) return execPython(p);
        }
    }

    return execUvRun(null);
}
