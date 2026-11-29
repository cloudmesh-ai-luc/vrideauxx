#!/usr/bin/env bash
set -euo pipefail

SHA="${1:?Usage: bash project/deploy.sh COMMIT_SHA [--check-only]}"
MODE="${2:-}"
KEY="${SSH_KEY:-$HOME/.ssh/488_JSkey.pem}"

cd "$(git rev-parse --show-toplevel)"
SHA="$(git rev-parse --verify "$SHA^{commit}")"

echo "Verifying GitHub Actions approval..."
python project/verify_ci.py "$SHA"

echo "Discovering Jetstream instance through CMX..."
INFO="$(cmx vm --cloud jetstream info secure-ai-devops)"
INFO="$(printf '%s\n' "$INFO" | tr -d '\r')"

if ! printf '%s\n' "$INFO" | grep -Eq '^[[:space:]]*State:[[:space:]]+ACTIVE[[:space:]]*$'; then
    echo "Deployment blocked: VM is not active."
    exit 1
fi

IP="$(printf '%s\n' "$INFO" | awk '$1 == "FloatingIP:" {print $2}')"

python -c 'import ipaddress, sys; ipaddress.IPv4Address(sys.argv[1])' "$IP"

TARGET="ubuntu@$IP"

echo "CMX discovered floating IP: $IP"

if [ "$MODE" = "--check-only" ]; then
    echo "Deployment preflight passed."
    exit 0
fi

SSH_OPTS=(
    -i "$KEY"
    -o IdentitiesOnly=yes
    -o StrictHostKeyChecking=yes
    -o ConnectTimeout=15
)

RELEASE="secure-ai-devops/releases/$SHA"

echo "Deploying commit $SHA"

ssh "${SSH_OPTS[@]}" "$TARGET" \
    "mkdir -p '$RELEASE'"

git archive "$SHA" \
    project/Dockerfile \
    project/main.py \
    project/requirements.txt \
    project/requirements-model.txt \
    | ssh "${SSH_OPTS[@]}" "$TARGET" \
    "tar -xf - -C '$RELEASE'"

ssh "${SSH_OPTS[@]}" "$TARGET" bash -s -- "$SHA" <<'REMOTE'
set -euo pipefail

SHA="$1"
NAME="secure-ai-devops"
IMAGE="secure-ai-devops:$SHA"

cd "$HOME/secure-ai-devops/releases/$SHA/project"

echo "Building deployment image..."
sudo docker build --pull -t "$IMAGE" .

echo "Verifying offline AI inference..."
sudo docker run --rm --network none "$IMAGE" python -c "
from main import classify_text
assert classify_text('I love this project')[0] == 'POSITIVE'
assert classify_text('This is terrible')[0] == 'NEGATIVE'
print('Offline inference passed.')
"

BACKUP=""

if sudo docker container inspect "$NAME" >/dev/null 2>&1; then
    BACKUP="$NAME-backup-$(date +%s)"
    sudo docker rename "$NAME" "$BACKUP"
fi

rollback() {
    result=$?
    if [ "$result" -ne 0 ]; then
        echo "Deployment failed. Rolling back."
        sudo docker rm -f "$NAME" || true

        if [ -n "$BACKUP" ]; then
            sudo docker rename "$BACKUP" "$NAME"
            sudo docker start "$NAME"
        fi
    fi
}
trap rollback EXIT

if [ -n "$BACKUP" ]; then
    sudo docker stop "$BACKUP"
fi

echo "Launching secured container..."
sudo docker run -d \
    --name "$NAME" \
    --restart unless-stopped \
    --security-opt no-new-privileges:true \
    --cap-drop ALL \
    --health-cmd "python -c \"import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=5)\"" \
    --health-interval 30s \
    --health-retries 3 \
    -p 127.0.0.1:8000:8000 \
    "$IMAGE"

echo "Checking application health..."

for attempt in $(seq 1 30); do
    if curl -fsS http://127.0.0.1:8000/health; then
        break
    fi
    sleep 2
done

curl -fsS http://127.0.0.1:8000/health
echo

curl -fsS -X POST \
    "http://127.0.0.1:8000/analyze?text=I%20love%20this%20project" \
    | python3 -c 'import json, sys; r=json.load(sys.stdin); print(r); assert r["sentiment"] == "POSITIVE"'

trap - EXIT

if [ -n "$BACKUP" ]; then
    sudo docker rm "$BACKUP" || true
fi

sudo docker ps

echo "Deployment successful."
REMOTE
