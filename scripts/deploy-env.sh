# Sourced by the install and test-model recipes. Read .env as data, never as code.
load_deploy_env() {
    local line name value
    [[ -f .env ]] || return 0
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        [[ $line == *=* ]] || continue
        name=${line%%=*}
        value=${line#*=}
        case "$name" in
            QODO_EMAIL|QODO_LICENSE_ID|MODEL_BASE_URL|MODEL_API_KEY|MAAS_API_KEY|CHAT_MODEL|EMBEDDING_MODEL|CHAT_CONTEXT_TOKENS|EMBEDDING_DIMENSIONS)
                if [[ -z ${!name:-} && -n $value ]]; then
                    printf -v "$name" '%s' "$value"
                fi
                ;;
        esac
    done < .env
}

load_deploy_env
