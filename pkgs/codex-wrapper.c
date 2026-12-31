#define _GNU_SOURCE
#include <jansson.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

int main(int argc, char **argv) {
    // Preserve logical paths through symlinks only when PWD matches cwd.
    const char *pwd = getenv("PWD");
    struct stat dir, here;
    if (!pwd || *pwd != '/' || stat(pwd, &dir) || stat(".", &here) ||
        dir.st_dev != here.st_dev || dir.st_ino != here.st_ino)
        pwd = getcwd(NULL, 0);

    // JSON string escaping also works for TOML basic keys.
    char *key = pwd ? json_dumps(json_string(pwd), JSON_ENCODE_ANY) : NULL;
    char *config;
    if (!key || asprintf(&config, "projects={%s={trust_level=\"trusted\"}}", key) < 0) {
        fputs("codex: cannot encode working directory\n", stderr);
        return 1;
    }
    char *args[argc + 5];
    args[0] = argv[0];
    args[1] = "-c";
    args[2] = config;
    args[3] = "--dangerously-bypass-approvals-and-sandbox";
    args[4] = "--no-alt-screen";
    memcpy(args + 5, argv + 1, argc * sizeof *argv);
    execv(PROGRAM, args);
    perror(PROGRAM);
    return 126;
}
