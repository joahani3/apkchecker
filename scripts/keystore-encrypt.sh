#!/usr/bin/env bash
# 서명 키스토어/keystore.properties 를 AES-256-CBC(PBKDF2 200000회)로 암호화해 keystore-enc/*.enc 로 저장.
# .enc 만 Git 에 커밋한다. 평문 원본은 삭제하지 않는다(암호화 검증 후 직접 판단).
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENC_DIR="$ROOT/keystore-enc"
command -v openssl >/dev/null || { echo "openssl 이 필요합니다." >&2; exit 1; }
umask 077

mapfile -d '' FILES < <(find "$ROOT" \( -name .git -o -name build -o -name .gradle -o -name node_modules -o -name keystore-enc \) -prune -o \
  -type f \( -name '*.jks' -o \( -name '*.keystore' ! -name 'debug.keystore' \) -o -name 'keystore.properties' -o -name 'keystore_credentials.txt' \) -print0)
if [ ${#FILES[@]} -eq 0 ]; then
  echo "암호화할 평문 키스토어/keystore.properties 가 없습니다. (다른 PC 에서 암호화해 .enc 를 push 한 뒤 pull 하세요)"; exit 0
fi

if [ -z "${KS_PASS:-}" ]; then
  printf '암호화 비밀번호: ' >&2; read -rs P1; echo >&2
  printf '비밀번호 확인:   ' >&2; read -rs P2; echo >&2
  [ -n "$P1" ] && [ "$P1" = "$P2" ] || { echo "비밀번호가 비었거나 일치하지 않습니다." >&2; exit 1; }
  KS_PASS="$P1"; unset P1 P2
fi
export KS_PASS
trap 'unset KS_PASS' EXIT
mkdir -p "$ENC_DIR"

rc=0
for f in "${FILES[@]}"; do
  rel="${f#"$ROOT"/}"; out="$ENC_DIR/${rel//\//__}.enc"
  if openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass env:KS_PASS -in "$f" -out "$out.tmp" \
     && openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass env:KS_PASS -in "$out.tmp" 2>/dev/null | cmp -s - "$f"; then
    mv -f "$out.tmp" "$out"; echo "OK   $rel -> keystore-enc/$(basename "$out")"
  else
    rm -f "$out.tmp"; echo "FAIL $rel" >&2; rc=1
  fi
done
[ $rc -eq 0 ] && echo "완료. keystore-enc/ 를 커밋하세요. 평문 원본은 git 에 올리지 마세요(.gitignore 처리됨)."
exit $rc
