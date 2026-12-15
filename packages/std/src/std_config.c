#include "../../../src/runtime/cyna.h"
#include <pthread.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

#ifdef __APPLE__
extern char ***_NSGetEnviron(void);
#else
extern char **environ;
#endif

typedef struct {
    uintptr_t raw;
} CynaConfigArcHandle;

extern CynaConfigArcHandle cyna_std_sync_arc_retain(CynaConfigArcHandle handle);
extern int cyna_std_sync_arc_release(CynaConfigArcHandle handle);

typedef struct {
    uint8_t is_some;
    CynaString value;
} CynaOptionalString;

typedef struct ConfigEnvNode {
    char *key;
    size_t key_len;
    char *value;
    size_t value_len;
    uint64_t hash;
    struct ConfigEnvNode *next;
} ConfigEnvNode;

typedef struct ConfigValueNode {
    char *key;
    size_t key_len;
    uintptr_t raw;
    uint64_t hash;
    struct ConfigValueNode *next;
} ConfigValueNode;

typedef struct {
    ConfigEnvNode **buckets;
    size_t bucket_count;
    size_t count;
} ConfigEnvTable;

typedef struct {
    ConfigValueNode **buckets;
    size_t bucket_count;
    size_t count;
} ConfigValueTable;

typedef struct {
    ConfigEnvTable env;
    ConfigValueTable values;
} ConfigSession;

static pthread_mutex_t config_mutex = PTHREAD_MUTEX_INITIALIZER;
static ConfigEnvTable active_env;
static ConfigValueTable active_values;
static int config_loaded = 0;

static uint64_t hash_bytes(const char *bytes, size_t length) {
    uint64_t hash = 14695981039346656037ull;
    for (size_t index = 0; index < length; index += 1) {
        hash ^= (unsigned char)bytes[index];
        hash *= 1099511628211ull;
    }
    return hash;
}

static int bytes_equal(const char *left, size_t left_len, const char *right, size_t right_len) {
    return left_len == right_len && (left_len == 0 || memcmp(left, right, left_len) == 0);
}

static char *copy_bytes(const char *source, size_t length) {
    char *copy = (char *)malloc(length + 1);
    if (copy == NULL) return NULL;
    if (length != 0) memcpy(copy, source, length);
    copy[length] = '\0';
    return copy;
}

static void free_env_node(ConfigEnvNode *node) {
    free(node->key);
    free(node->value);
    free(node);
}

static void free_value_node(ConfigValueNode *node) {
    if (node->raw != 0) {
        const int ignored = cyna_std_sync_arc_release((CynaConfigArcHandle){ .raw = node->raw });
        (void)ignored;
    }
    free(node->key);
    free(node);
}

static void free_env_table(ConfigEnvTable *table) {
    for (size_t bucket = 0; bucket < table->bucket_count; bucket += 1) {
        ConfigEnvNode *node = table->buckets[bucket];
        while (node != NULL) {
            ConfigEnvNode *next = node->next;
            free_env_node(node);
            node = next;
        }
    }
    free(table->buckets);
    table->buckets = NULL;
    table->bucket_count = 0;
    table->count = 0;
}

static void free_value_table(ConfigValueTable *table) {
    for (size_t bucket = 0; bucket < table->bucket_count; bucket += 1) {
        ConfigValueNode *node = table->buckets[bucket];
        while (node != NULL) {
            ConfigValueNode *next = node->next;
            free_value_node(node);
            node = next;
        }
    }
    free(table->buckets);
    table->buckets = NULL;
    table->bucket_count = 0;
    table->count = 0;
}

static int grow_env_table(ConfigEnvTable *table) {
    const size_t next_count = table->bucket_count == 0 ? 16 : table->bucket_count * 2;
    ConfigEnvNode **buckets = (ConfigEnvNode **)calloc(next_count, sizeof(ConfigEnvNode *));
    if (buckets == NULL) return 1;
    for (size_t bucket = 0; bucket < table->bucket_count; bucket += 1) {
        ConfigEnvNode *node = table->buckets[bucket];
        while (node != NULL) {
            ConfigEnvNode *next = node->next;
            const size_t index = (size_t)node->hash & (next_count - 1);
            node->next = buckets[index];
            buckets[index] = node;
            node = next;
        }
    }
    free(table->buckets);
    table->buckets = buckets;
    table->bucket_count = next_count;
    return 0;
}

static int grow_value_table(ConfigValueTable *table) {
    const size_t next_count = table->bucket_count == 0 ? 16 : table->bucket_count * 2;
    ConfigValueNode **buckets = (ConfigValueNode **)calloc(next_count, sizeof(ConfigValueNode *));
    if (buckets == NULL) return 1;
    for (size_t bucket = 0; bucket < table->bucket_count; bucket += 1) {
        ConfigValueNode *node = table->buckets[bucket];
        while (node != NULL) {
            ConfigValueNode *next = node->next;
            const size_t index = (size_t)node->hash & (next_count - 1);
            node->next = buckets[index];
            buckets[index] = node;
            node = next;
        }
    }
    free(table->buckets);
    table->buckets = buckets;
    table->bucket_count = next_count;
    return 0;
}

static int insert_env_node(ConfigEnvTable *table, ConfigEnvNode *node) {
    if (table->bucket_count == 0 || (table->count + 1) * 4 > table->bucket_count * 3) {
        if (grow_env_table(table) != 0) return 1;
    }
    const size_t index = (size_t)node->hash & (table->bucket_count - 1);
    node->next = table->buckets[index];
    table->buckets[index] = node;
    table->count += 1;
    return 0;
}

static int insert_value_node(ConfigValueTable *table, ConfigValueNode *node) {
    if (table->bucket_count == 0 || (table->count + 1) * 4 > table->bucket_count * 3) {
        if (grow_value_table(table) != 0) return 1;
    }
    const size_t index = (size_t)node->hash & (table->bucket_count - 1);
    node->next = table->buckets[index];
    table->buckets[index] = node;
    table->count += 1;
    return 0;
}

static ConfigEnvNode *find_env_node(const ConfigEnvTable *table, const char *key, size_t key_len, uint64_t hash) {
    if (table->bucket_count == 0) return NULL;
    const size_t index = (size_t)hash & (table->bucket_count - 1);
    for (ConfigEnvNode *node = table->buckets[index]; node != NULL; node = node->next) {
        if (node->hash == hash && bytes_equal(node->key, node->key_len, key, key_len)) return node;
    }
    return NULL;
}

static ConfigValueNode *find_value_node(const ConfigValueTable *table, const char *key, size_t key_len, uint64_t hash) {
    if (table->bucket_count == 0) return NULL;
    const size_t index = (size_t)hash & (table->bucket_count - 1);
    for (ConfigValueNode *node = table->buckets[index]; node != NULL; node = node->next) {
        if (node->hash == hash && bytes_equal(node->key, node->key_len, key, key_len)) return node;
    }
    return NULL;
}

static char **environment_entries(void) {
#ifdef __APPLE__
    char ***environment = _NSGetEnviron();
    return environment == NULL ? NULL : *environment;
#else
    return environ;
#endif
}

static CynaString copy_abi_string(const char *source, size_t length) {
    CynaBytes bytes = {
        .ptr = (unsigned char *)source,
        .len = (int64_t)length,
    };
    return cyna_string_from_bytes(bytes);
}

static int snapshot_environment(ConfigEnvTable *out) {
    *out = (ConfigEnvTable){ 0 };
    char **entries = environment_entries();
    if (entries == NULL) return 0;

    for (size_t index = 0; entries[index] != NULL; index += 1) {
        const char *entry = entries[index];
        const char *separator = strchr(entry, '=');
        if (separator == NULL) continue;

        const size_t key_len = (size_t)(separator - entry);
        const size_t value_len = strlen(separator + 1);
        ConfigEnvNode *node = (ConfigEnvNode *)malloc(sizeof(ConfigEnvNode));
        if (node == NULL) {
            free_env_table(out);
            return 1;
        }
        node->key = copy_bytes(entry, key_len);
        node->value = copy_bytes(separator + 1, value_len);
        if (node->key == NULL || node->value == NULL) {
            free(node->key);
            free(node->value);
            free(node);
            free_env_table(out);
            return 1;
        }
        node->key_len = key_len;
        node->value_len = value_len;
        node->hash = hash_bytes(node->key, node->key_len);
        node->next = NULL;
        if (insert_env_node(out, node) != 0) {
            free_env_node(node);
            free_env_table(out);
            return 1;
        }
    }
    return 0;
}

uintptr_t cyna_std_config_session_begin(void) {
    ConfigSession *session = (ConfigSession *)calloc(1, sizeof(ConfigSession));
    if (session == NULL) return 0;
    if (snapshot_environment(&session->env) != 0) {
        free(session);
        return 0;
    }
    return (uintptr_t)session;
}

CynaOptionalString cyna_std_config_session_env(uintptr_t token, CynaString key) {
    ConfigSession *session = (ConfigSession *)(uintptr_t)token;
    if (session == NULL) return (CynaOptionalString){ .is_some = 0 };
    const int64_t key_length = cyna_string_logical_len(key);
    if (key_length < 0) return (CynaOptionalString){ .is_some = 0 };
    const uint64_t hash = hash_bytes(key.ptr, (size_t)key_length);
    const ConfigEnvNode *node = find_env_node(&session->env, key.ptr, (size_t)key_length, hash);
    if (node == NULL) return (CynaOptionalString){ .is_some = 0 };
    return (CynaOptionalString){
        .is_some = 1,
        .value = copy_abi_string(node->value, node->value_len),
    };
}

int cyna_std_config_session_stage(uintptr_t token, CynaString key, uintptr_t raw) {
    ConfigSession *session = (ConfigSession *)(uintptr_t)token;
    if (session == NULL || raw == 0) return 2;
    const int64_t key_length = cyna_string_logical_len(key);
    if (key_length <= 0) return 2;
    const uint64_t hash = hash_bytes(key.ptr, (size_t)key_length);
    if (find_value_node(&session->values, key.ptr, (size_t)key_length, hash) != NULL) {
        return 1;
    }

    CynaConfigArcHandle retained = cyna_std_sync_arc_retain((CynaConfigArcHandle){ .raw = raw });
    if (retained.raw == 0) return 2;
    ConfigValueNode *node = (ConfigValueNode *)malloc(sizeof(ConfigValueNode));
    if (node == NULL) {
        const int ignored = cyna_std_sync_arc_release(retained);
        (void)ignored;
        return 2;
    }
    node->key = copy_bytes(key.ptr, (size_t)key_length);
    if (node->key == NULL) {
        free(node);
        const int ignored = cyna_std_sync_arc_release(retained);
        (void)ignored;
        return 2;
    }
    node->key_len = (size_t)key_length;
    node->raw = retained.raw;
    node->hash = hash;
    node->next = NULL;
    if (insert_value_node(&session->values, node) != 0) {
        free_value_node(node);
        return 2;
    }
    return 0;
}

void cyna_std_config_session_commit(uintptr_t token) {
    ConfigSession *session = (ConfigSession *)(uintptr_t)token;
    if (session == NULL) return;

    pthread_mutex_lock(&config_mutex);
    ConfigEnvTable old_env = active_env;
    ConfigValueTable old_values = active_values;
    active_env = session->env;
    active_values = session->values;
    config_loaded = 1;
    pthread_mutex_unlock(&config_mutex);

    free_env_table(&old_env);
    free_value_table(&old_values);
    free(session);
}

void cyna_std_config_session_abort(uintptr_t token) {
    ConfigSession *session = (ConfigSession *)(uintptr_t)token;
    if (session == NULL) return;
    free_env_table(&session->env);
    free_value_table(&session->values);
    free(session);
}

int cyna_std_config_lookup(CynaString key, uintptr_t *out) {
    if (out == NULL) return 2;
    const int64_t key_length = cyna_string_logical_len(key);
    if (key_length < 0) return 2;
    const uint64_t hash = hash_bytes(key.ptr, (size_t)key_length);

    pthread_mutex_lock(&config_mutex);
    if (!config_loaded) {
        pthread_mutex_unlock(&config_mutex);
        return 2;
    }
    const ConfigValueNode *node = find_value_node(&active_values, key.ptr, (size_t)key_length, hash);
    if (node == NULL) {
        pthread_mutex_unlock(&config_mutex);
        return 1;
    }
    const CynaConfigArcHandle retained = cyna_std_sync_arc_retain((CynaConfigArcHandle){ .raw = node->raw });
    *out = (uintptr_t)retained.raw;
    pthread_mutex_unlock(&config_mutex);
    return retained.raw == 0 ? 2 : 0;
}

bool cyna_std_config_replace_value(CynaString key, uintptr_t raw) {
    if (raw == 0) return 0;
    const int64_t key_length = cyna_string_logical_len(key);
    if (key_length <= 0) return 0;
    const uint64_t hash = hash_bytes(key.ptr, (size_t)key_length);

    CynaConfigArcHandle replacement = cyna_std_sync_arc_retain((CynaConfigArcHandle){ .raw = raw });
    if (replacement.raw == 0) return 0;

    uintptr_t previous = 0;
    int replaced = 0;
    pthread_mutex_lock(&config_mutex);
    if (config_loaded) {
        ConfigValueNode *node = find_value_node(&active_values, key.ptr, (size_t)key_length, hash);
        if (node != NULL) {
            previous = node->raw;
            node->raw = replacement.raw;
            replaced = 1;
        }
    }
    pthread_mutex_unlock(&config_mutex);

    if (!replaced) {
        const int ignored = cyna_std_sync_arc_release(replacement);
        (void)ignored;
        return 0;
    }
    if (previous != 0) {
        const int ignored = cyna_std_sync_arc_release((CynaConfigArcHandle){ .raw = previous });
        (void)ignored;
    }
    return 1;
}

CynaOptionalString cyna_std_config_raw_get(CynaString key) {
    const int64_t key_length = cyna_string_logical_len(key);
    if (key_length < 0) return (CynaOptionalString){ .is_some = 0 };
    const uint64_t hash = hash_bytes(key.ptr, (size_t)key_length);

    pthread_mutex_lock(&config_mutex);
    const ConfigEnvNode *node = find_env_node(&active_env, key.ptr, (size_t)key_length, hash);
    if (node == NULL) {
        pthread_mutex_unlock(&config_mutex);
        return (CynaOptionalString){ .is_some = 0 };
    }
    const CynaString value = copy_abi_string(node->value, node->value_len);
    pthread_mutex_unlock(&config_mutex);
    return (CynaOptionalString){ .is_some = 1, .value = value };
}
