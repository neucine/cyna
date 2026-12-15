#include "../../../src/runtime/cyna.h"
#include <pthread.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#ifdef __APPLE__
extern char ***_NSGetEnviron(void);
#else
extern char **environ;
#endif

typedef struct {
    uint8_t is_some;
    CynaString value;
} CynaOptionalString;

typedef enum {
    CYNA_CONFIG_BOOL = 0,
    CYNA_CONFIG_I8,
    CYNA_CONFIG_I16,
    CYNA_CONFIG_I32,
    CYNA_CONFIG_I64,
    CYNA_CONFIG_ISIZE,
    CYNA_CONFIG_U8,
    CYNA_CONFIG_U16,
    CYNA_CONFIG_U32,
    CYNA_CONFIG_U64,
    CYNA_CONFIG_USIZE,
    CYNA_CONFIG_F32,
    CYNA_CONFIG_F64,
    CYNA_CONFIG_STRING,
} CynaConfigKind;

typedef struct ConfigEnvNode {
    char *key;
    size_t key_len;
    char *value;
    size_t value_len;
    uint64_t hash;
    struct ConfigEnvNode *next;
} ConfigEnvNode;

typedef union {
    bool bool_value;
    int8_t i8_value;
    int16_t i16_value;
    int32_t i32_value;
    int64_t i64_value;
    intptr_t isize_value;
    uint8_t u8_value;
    uint16_t u16_value;
    uint32_t u32_value;
    uint64_t u64_value;
    uintptr_t usize_value;
    float f32_value;
    double f64_value;
    CynaString string_value;
} CynaConfigValue;

typedef struct ConfigValueNode {
    char *key;
    size_t key_len;
    uint64_t hash;
    int32_t kind;
    CynaConfigValue value;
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

static int scalar_kind(int32_t kind) {
    return kind >= CYNA_CONFIG_BOOL && kind < CYNA_CONFIG_STRING;
}

static size_t scalar_size(int32_t kind) {
    switch (kind) {
        case CYNA_CONFIG_BOOL:
            return sizeof(bool);
        case CYNA_CONFIG_I8:
            return sizeof(int8_t);
        case CYNA_CONFIG_I16:
            return sizeof(int16_t);
        case CYNA_CONFIG_I32:
            return sizeof(int32_t);
        case CYNA_CONFIG_I64:
            return sizeof(int64_t);
        case CYNA_CONFIG_ISIZE:
            return sizeof(intptr_t);
        case CYNA_CONFIG_U8:
            return sizeof(uint8_t);
        case CYNA_CONFIG_U16:
            return sizeof(uint16_t);
        case CYNA_CONFIG_U32:
            return sizeof(uint32_t);
        case CYNA_CONFIG_U64:
            return sizeof(uint64_t);
        case CYNA_CONFIG_USIZE:
            return sizeof(uintptr_t);
        case CYNA_CONFIG_F32:
            return sizeof(float);
        case CYNA_CONFIG_F64:
            return sizeof(double);
        default:
            return 0;
    }
}

static void free_env_node(ConfigEnvNode *node) {
    free(node->key);
    free(node->value);
    free(node);
}

static void free_value_node(ConfigValueNode *node) {
    if (node->kind == CYNA_CONFIG_STRING) {
        cyna_string_release(node->value.string_value);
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

static ConfigEnvNode *find_env_node(
    const ConfigEnvTable *table,
    const char *key,
    size_t key_len,
    uint64_t hash
) {
    if (table->bucket_count == 0) return NULL;
    const size_t index = (size_t)hash & (table->bucket_count - 1);
    for (ConfigEnvNode *node = table->buckets[index]; node != NULL; node = node->next) {
        if (node->hash == hash && bytes_equal(node->key, node->key_len, key, key_len)) return node;
    }
    return NULL;
}

static ConfigValueNode *find_value_node(
    const ConfigValueTable *table,
    const char *key,
    size_t key_len,
    uint64_t hash
) {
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

static ConfigValueNode *allocate_value_node(
    CynaString key,
    size_t key_length,
    uint64_t hash,
    int32_t kind
) {
    ConfigValueNode *node = (ConfigValueNode *)calloc(1, sizeof(ConfigValueNode));
    if (node == NULL) return NULL;
    node->key = copy_bytes(key.ptr, key_length);
    if (node->key == NULL) {
        free(node);
        return NULL;
    }
    node->key_len = key_length;
    node->hash = hash;
    node->kind = kind;
    return node;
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

int cyna_std_config_session_stage_scalar(
    uintptr_t token,
    CynaString key,
    int32_t kind,
    const void *raw
) {
    ConfigSession *session = (ConfigSession *)(uintptr_t)token;
    if (session == NULL || raw == NULL || !scalar_kind(kind)) return 2;
    const int64_t key_length = cyna_string_logical_len(key);
    if (key_length <= 0) return 2;
    const uint64_t hash = hash_bytes(key.ptr, (size_t)key_length);
    if (find_value_node(&session->values, key.ptr, (size_t)key_length, hash) != NULL) {
        return 1;
    }

    ConfigValueNode *node = allocate_value_node(key, (size_t)key_length, hash, kind);
    if (node == NULL) return 2;
    memcpy(&node->value, raw, scalar_size(kind));
    if (insert_value_node(&session->values, node) != 0) {
        free_value_node(node);
        return 2;
    }
    return 0;
}

int cyna_std_config_session_stage_string(uintptr_t token, CynaString key, CynaString value) {
    ConfigSession *session = (ConfigSession *)(uintptr_t)token;
    if (session == NULL) return 2;
    const int64_t key_length = cyna_string_logical_len(key);
    if (key_length <= 0) return 2;
    const uint64_t hash = hash_bytes(key.ptr, (size_t)key_length);
    if (find_value_node(&session->values, key.ptr, (size_t)key_length, hash) != NULL) {
        return 1;
    }

    ConfigValueNode *node = allocate_value_node(
        key,
        (size_t)key_length,
        hash,
        CYNA_CONFIG_STRING
    );
    if (node == NULL) return 2;
    node->value.string_value = cyna_string_share(value);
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

int cyna_std_config_lookup_scalar(CynaString key, int32_t kind, void *out) {
    if (out == NULL || !scalar_kind(kind)) return 2;
    const int64_t key_length = cyna_string_logical_len(key);
    if (key_length < 0) return 2;
    const uint64_t hash = hash_bytes(key.ptr, (size_t)key_length);

    int status = 2;
    pthread_mutex_lock(&config_mutex);
    if (config_loaded) {
        const ConfigValueNode *node = find_value_node(
            &active_values,
            key.ptr,
            (size_t)key_length,
            hash
        );
        if (node == NULL) {
            status = 1;
        } else if (node->kind == kind) {
            memcpy(out, &node->value, scalar_size(kind));
            status = 0;
        }
    }
    pthread_mutex_unlock(&config_mutex);
    return status;
}

CynaOptionalString cyna_std_config_lookup_string(CynaString key) {
    CynaOptionalString result = { .is_some = 0 };
    const int64_t key_length = cyna_string_logical_len(key);
    if (key_length < 0) return result;
    const uint64_t hash = hash_bytes(key.ptr, (size_t)key_length);

    pthread_mutex_lock(&config_mutex);
    if (config_loaded) {
        const ConfigValueNode *node = find_value_node(
            &active_values,
            key.ptr,
            (size_t)key_length,
            hash
        );
        if (node != NULL && node->kind == CYNA_CONFIG_STRING) {
            result.is_some = 1;
            result.value = cyna_string_share(node->value.string_value);
        }
    }
    pthread_mutex_unlock(&config_mutex);
    return result;
}

bool cyna_std_config_replace_scalar(CynaString key, int32_t kind, const void *raw) {
    if (raw == NULL || !scalar_kind(kind)) return false;
    const int64_t key_length = cyna_string_logical_len(key);
    if (key_length <= 0) return false;
    const uint64_t hash = hash_bytes(key.ptr, (size_t)key_length);
    const size_t size = scalar_size(kind);

    int replaced = 0;
    pthread_mutex_lock(&config_mutex);
    if (config_loaded) {
        ConfigValueNode *node = find_value_node(
            &active_values,
            key.ptr,
            (size_t)key_length,
            hash
        );
        if (node != NULL && node->kind == kind) {
            memcpy(&node->value, raw, size);
            replaced = 1;
        }
    }
    pthread_mutex_unlock(&config_mutex);
    return replaced != 0;
}

bool cyna_std_config_replace_string(CynaString key, CynaString value) {
    const int64_t key_length = cyna_string_logical_len(key);
    if (key_length <= 0) return false;
    const uint64_t hash = hash_bytes(key.ptr, (size_t)key_length);
    const CynaString replacement = cyna_string_share(value);

    CynaString previous = { 0 };
    int replaced = 0;
    pthread_mutex_lock(&config_mutex);
    if (config_loaded) {
        ConfigValueNode *node = find_value_node(
            &active_values,
            key.ptr,
            (size_t)key_length,
            hash
        );
        if (node != NULL && node->kind == CYNA_CONFIG_STRING) {
            previous = node->value.string_value;
            node->value.string_value = replacement;
            replaced = 1;
        }
    }
    pthread_mutex_unlock(&config_mutex);

    if (!replaced) {
        cyna_string_release(replacement);
        return false;
    }
    cyna_string_release(previous);
    return true;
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
