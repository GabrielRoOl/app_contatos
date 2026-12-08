#!/usr/bin/env bash
# Criptografa os dumps que estão em claro em ~/backups-contatos e confere cada um descriptografando.
# Uso: criptografar-antigos.sh <chave-privada> [--apagar]
#   Sem --apagar os originais ficam. Com --apagar, só é apagado o original cuja cópia conferiu byte a byte.
#   <chave-privada>: o arquivo do age-keygen, protegido por senha (a senha é pedida uma vez) ou não.
set -uo pipefail
umask 077
DESTINO="${BACKUP_DESTINO:-$HOME/backups-contatos}"
CHAVE_PUBLICA="${BACKUP_CHAVE_PUBLICA:-$HOME/.config/contatos-backup/chave-publica.txt}"
CHAVE="${1:-}"
APAGAR="${2:-}"
if [ ! -s "$CHAVE" ] || { [ -n "$APAGAR" ] && [ "$APAGAR" != "--apagar" ]; }; then
  echo "uso: $0 <chave-privada> [--apagar]" >&2; exit 2
fi
[ -s "$CHAVE_PUBLICA" ] || { echo "chave pública não encontrada: $CHAVE_PUBLICA" >&2; exit 1; }

# a chave aberta só existe em RAM e some na saída
TMP="$(mktemp -d "${XDG_RUNTIME_DIR:?}/contatos-chave.XXXXXX")" || exit 1
trap 'rm -rf "$TMP"' EXIT
trap 'exit 130' INT TERM HUP
if grep -q '^AGE-SECRET-KEY-' "$CHAVE"; then
  identidade="$CHAVE"
else
  identidade="$TMP/identidade"
  age -d -o "$identidade" "$CHAVE" || { echo "não consegui abrir a chave" >&2; exit 1; }
fi

ok=0; falhas=0
for f in "$DESTINO"/contatos-*.sql.gz; do
  [ -e "$f" ] || continue
  saida="$f.age"
  if [ ! -e "$saida" ]; then
    if age -R "$CHAVE_PUBLICA" -o "$saida.tmp" "$f" && touch -r "$f" "$saida.tmp"; then
      mv "$saida.tmp" "$saida"
    else
      rm -f "$saida.tmp"; echo "FALHOU ao criptografar: $f" >&2; falhas=$((falhas + 1)); continue
    fi
  fi
  if age -d -i "$identidade" "$saida" 2>/dev/null | cmp -s - "$f"; then
    ok=$((ok + 1))
    [ "$APAGAR" = "--apagar" ] && rm -f "$f" "$f.ok"
  else
    echo "NAO CONFERE (original mantido): $f" >&2; falhas=$((falhas + 1))
  fi
done

echo "conferidos: $ok; falhas: $falhas$([ "$APAGAR" = "--apagar" ] && echo '; originais conferidos apagados')"
[ "$falhas" -eq 0 ]
