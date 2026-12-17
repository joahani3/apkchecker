#!/usr/bin/env bash
# 사용법: scripts/release-build.sh [apk|aab|both]   (기본 both)
# 비밀번호 입력 → keystore-enc/*.enc 복호화 → 릴리스 빌드 → 성공/실패/중단과 무관하게 복호화한 평문 즉시 삭제.
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENC_DIR="$ROOT/keystore-enc"
MODE="${1:-both}"
case "$MODE" in apk) TASKS=(assembleRelease);; aab) TASKS=(bundleRelease);; both) TASKS=(assembleRelease bundleRelease);;
  *) echo "사용법: $0 [apk|aab|both]" >&2; exit 2;; esac
command -v openssl >/dev/null || { echo "openssl 이 필요합니다." >&2; exit 1; }
[ -x "$ROOT/gradlew" ] || { echo "gradlew 가 없습니다." >&2; exit 1; }
umask 077

CREATED=()
cleanup() {
  local f
  for f in "${CREATED[@]:-}"; do [ -n "$f" ] && rm -f -- "$f" "$f.dec.tmp"; done
  unset KS_PASS STORE_PASSWORD KEY_PASSWORD KEY_ALIAS KEYSTORE_PATH
}
trap cleanup EXIT
trap 'echo; echo "중단됨 - 평문 삭제 중..." >&2; exit 130' INT TERM HUP

shopt -s nullglob
ENCS=("$ENC_DIR"/*.enc)
[ ${#ENCS[@]} -gt 0 ] || { echo "keystore-enc/*.enc 가 없습니다. 먼저 scripts/keystore-encrypt.sh 로 암호화하세요." >&2; exit 1; }

printf '키 복호화 비밀번호: ' >&2; read -rs KS_PASS; echo >&2
export KS_PASS
JKS=(); PROPS=""
for e in "${ENCS[@]}"; do
  rel="$(basename "${e%.enc}")"; rel="${rel//__//}"; dest="$ROOT/$rel"
  if [ -e "$dest" ]; then echo "건너뜀(이미 평문 존재, 삭제하지 않음): $rel"; src_existing=1; else src_existing=0; fi
  if [ $src_existing -eq 0 ]; then
    CREATED+=("$dest"); mkdir -p "$(dirname "$dest")"
    if ! openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass env:KS_PASS -in "$e" -out "$dest.dec.tmp" 2>/dev/null; then
      echo "복호화 실패(비밀번호 오류?): $rel" >&2; exit 1
    fi
    mv -f "$dest.dec.tmp" "$dest"
  fi
  case "$rel" in *.jks|*.keystore) JKS+=("$dest");; */keystore.properties|keystore.properties) PROPS="$dest";; esac
done
unset KS_PASS

# 기존 Gradle 설정(환경변수 KEYSTORE_PATH/STORE_PASSWORD/KEY_PASSWORD/KEY_ALIAS 또는 keystore.properties)과 연동
getp() { grep -E "^$1[[:space:]]*=" "$PROPS" | head -1 | cut -d= -f2- | tr -d '\r'; }
if [ -n "$PROPS" ]; then
  v="$(getp storePassword)"; [ -n "$v" ] && export STORE_PASSWORD="$v"
  v="$(getp keyPassword)";   [ -n "$v" ] && export KEY_PASSWORD="$v"
  v="$(getp keyAlias)";      [ -n "$v" ] && export KEY_ALIAS="$v"
fi
[ ${#JKS[@]} -eq 1 ] && export KEYSTORE_PATH="${JKS[0]}"   # 키스토어가 여러 개면 Gradle 기본 경로 사용
if [ -z "${STORE_PASSWORD:-}" ] && grep -qE 'STORE_PASSWORD' "$ROOT"/app/build.gradle* 2>/dev/null; then
  printf '키스토어(store) 비밀번호: ' >&2; read -rs STORE_PASSWORD; echo >&2
  printf '키(key) 비밀번호 [엔터=동일]: ' >&2; read -rs KEY_PASSWORD; echo >&2
  : "${KEY_PASSWORD:=$STORE_PASSWORD}"; export STORE_PASSWORD KEY_PASSWORD
fi

cd "$ROOT" && ./gradlew "${TASKS[@]}"
rc=$?
[ $rc -eq 0 ] && echo "빌드 성공: app/build/outputs/{apk,bundle}/release" || echo "빌드 실패 (exit $rc)" >&2
exit $rc
