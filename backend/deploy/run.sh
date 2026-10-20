#!/usr/bin/env bash
# Starts the API with settings from group-expenses.env (next to this script, or ENV_FILE=...).
# The env file is read literally (same format systemd and `docker --env-file` use): no quoting needed,
# and variables already set in the shell take precedence, e.g. APP_UPLOAD_DIR=./data/uploads ./run.sh
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
ENV_FILE="${ENV_FILE:-$DIR/group-expenses.env}"
while IFS= read -r line || [ -n "$line" ]; do
  [[ "$line" =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || continue
  key="${BASH_REMATCH[1]}"
  [ -n "${!key+x}" ] || export "$key=${BASH_REMATCH[2]}"
done < "$ENV_FILE"
JAR="${JAR:-$DIR/group-expenses.war}"
[ -f "$JAR" ] || JAR="$DIR/../target/group-expenses.war"
mkdir -p "$APP_UPLOAD_DIR"
# shellcheck disable=SC2086
exec "${JAVA_HOME:+$JAVA_HOME/bin/}java" ${JAVA_OPTS:-} -jar "$JAR"
