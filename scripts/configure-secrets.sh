#!/bin/sh
set -eu
umask 077

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
project_dir=$(CDPATH= cd -- "$script_dir/.." && pwd)
env_file=${1:-"$project_dir/.env"}
output_file="$project_dir/Config/Secrets.xcconfig"

if [ ! -f "$env_file" ]; then
    echo "Không tìm thấy $env_file. Hãy sao chép .env.example thành .env trước." >&2
    exit 1
fi

temporary_file=$(mktemp "$project_dir/Config/Secrets.xcconfig.tmp.XXXXXX")
trap 'rm -f "$temporary_file"' EXIT HUP INT TERM

while IFS='=' read -r raw_key raw_value || [ -n "$raw_key" ]; do
    key=$(printf '%s' "$raw_key" | tr -d '[:space:]')

    case "$key" in
        ''|'#'*) continue ;;
        OPENAI_API_KEY|OPENAI_MODEL) ;;
        *) continue ;;
    esac

    value=$(printf '%s' "$raw_value" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
    case "$value" in
        \"*\") value=$(printf '%s' "$value" | sed -e 's/^"//' -e 's/"$//') ;;
        \'*\') value=$(printf '%s' "$value" | sed -e "s/^'//" -e "s/'$//") ;;
    esac

    printf '%s = %s\n' "$key" "$value" >> "$temporary_file"
done < "$env_file"

if ! grep -q '^OPENAI_API_KEY = .' "$temporary_file"; then
    echo "OPENAI_API_KEY đang trống hoặc thiếu trong $env_file." >&2
    rm -f "$temporary_file"
    exit 1
fi

if ! grep -q '^OPENAI_MODEL = .' "$temporary_file"; then
    printf '%s\n' 'OPENAI_MODEL = gpt-5.6-sol' >> "$temporary_file"
fi

mv "$temporary_file" "$output_file"
trap - EXIT HUP INT TERM
chmod 600 "$output_file"
echo "Đã tạo Config/Secrets.xcconfig cho Debug. Release không nhúng API key."
