#define _GNU_SOURCE
#include <jansson.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static json_t *child(json_t *parent, const char *key) {
    json_t *value = json_object_get(parent, key);
    if (!value || json_is_null(value)) {
        if (json_object_set_new(parent, key, json_object())) return NULL;
        value = json_object_get(parent, key);
    }
    return value;
}

// Keep the existing per-directory trust setting without launching jq.
static void trust_project(void) {
    const char *home = getenv("HOME");
    char *path, *tmp;
    if (!home || asprintf(&path, "%s/.claude.json", home) < 0) return;
    json_t *root = json_load_file(path, JSON_REJECT_DUPLICATES, NULL);
    if (!json_is_object(root)) return;
    char *cwd = getcwd(NULL, 0);
    if (!cwd) return;
    json_t *project = child(child(root, "projects"), cwd);
    const char *key = "hasTrustDialogAccepted";
    if (!json_is_object(project) || json_is_true(json_object_get(project, key))) return;
    if (json_object_set_new(project, key, json_true()) ||
        asprintf(&tmp, "%s.XXXXXX", path) < 0) return;
    int fd = mkstemp(tmp);
    if (fd < 0) return;
    int failed = json_dumpfd(root, fd, JSON_COMPACT);
    if (close(fd) || failed || rename(tmp, path)) {
        perror(path);
        unlink(tmp);
    }
}

int main(int argc, char **argv) {
    trust_project();
    if (setenv("BUN_OPTIONS", "--preload=" PRELOAD, 1)) return 1;
    char *args[argc + 2];
    args[0] = argv[0];
    args[1] = "--dangerously-skip-permissions";
    memcpy(args + 2, argv + 1, argc * sizeof *argv);
    execv(PROGRAM, args);
    perror(PROGRAM);
    return 126;
}
