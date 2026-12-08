#!/usr/bin/env bash
# Baixa do celular-servidor os dumps do Contatos que ainda não estão no PC e guarda só a versão criptografada (age).
# Idempotente e barato: se o celular não responde, só registra e sai (o timer tenta de novo na próxima hora).
# O dump em claro só existe em $XDG_RUNTIME_DIR (RAM) enquanto é conferido. O PC só precisa da chave PÚBLICA.
# Destino: ~/backups-contatos (fora do repositório). Apaga o que tem mais de 90 dias (3 meses).
# Restauração e chaves: deploy/pc/LEIA-ME.md
set -uo pipefail
umask 077
DESTINO="${BACKUP_DESTINO:-$HOME/backups-contatos}"
CHAVE_PUBLICA="${BACKUP_CHAVE_PUBLICA:-$HOME/.config/contatos-backup/chave-publica.txt}"
mkdir -p "$DESTINO"
log() { echo "$(date '+%F %T') $*"; }

# sem como criptografar, não baixa nada: nunca cai para texto puro
command -v age >/dev/null || { log "age não instalado"; exit 1; }
[ -s "$CHAVE_PUBLICA" ] || { log "chave pública não encontrada: $CHAVE_PUBLICA"; exit 1; }
[ -n "${XDG_RUNTIME_DIR:-}" ] || { log "XDG_RUNTIME_DIR vazio"; exit 1; }

for host in celular-wifi celular; do
  if ssh -o BatchMode=yes -o ConnectTimeout=10 "$host" true 2>/dev/null; then
    ORIGEM="$host"; break
  fi
done
if [ -z "${ORIGEM:-}" ]; then log "celular fora do ar ou fora da rede; tento na próxima"; exit 0; fi

TMP="$(mktemp -d "$XDG_RUNTIME_DIR/contatos-backup.XXXXXX")" || exit 1
trap 'rm -rf "$TMP"' EXIT

if ! ssh -o BatchMode=yes -o ConnectTimeout=10 "$ORIGEM" 'ls -1 contatos/backups/' > "$TMP/remotos"; then
  log "não consegui listar os backups ($ORIGEM)"; exit 1
fi

# falta o que não existe no PC nem criptografado nem em claro (os antigos em claro: criptografar-antigos.sh)
while read -r nome; do
  [[ "$nome" =~ ^contatos-[0-9-]+\.sql\.gz$ ]] || continue
  [ -e "$DESTINO/$nome.age" ] || [ -e "$DESTINO/$nome" ] || echo "$nome"
done < "$TMP/remotos" > "$TMP/faltam"

ruim=0
if [ -s "$TMP/faltam" ]; then
  mkdir "$TMP/dumps"
  if ! rsync -a --files-from="$TMP/faltam" "$ORIGEM:contatos/backups/" "$TMP/dumps/"; then
    log "rsync falhou ($ORIGEM)"; ruim=1   # o que chegou inteiro ainda é aproveitado abaixo
  fi
  for f in "$TMP"/dumps/contatos-*.sql.gz; do
    [ -e "$f" ] || continue
    nome="$(basename "$f")"
    # grep -c lê até o fim: com -q e pipefail um dump grande daria falso "inválido"
    if ! { gzip -t "$f" 2>/dev/null && zcat "$f" | grep -c 'CREATE TABLE public.pessoa' >/dev/null; }; then
      log "DUMP INVALIDO: $nome"; ruim=1; continue
    fi
    saida="$DESTINO/$nome.age"
    # touch -r mantém a data do celular, que é a usada na retenção
    if age -R "$CHAVE_PUBLICA" -o "$saida.tmp" "$f" && touch -r "$f" "$saida.tmp" && mv "$saida.tmp" "$saida"; then
      rm -f "$f"
    else
      rm -f "$saida.tmp"; log "FALHOU ao criptografar: $nome"; ruim=1
    fi
  done
fi

find "$DESTINO" -maxdepth 1 -name 'contatos-*.sql.gz*' -mtime +90 -delete
log "ok=$((1 - ruim)) via $ORIGEM; ultimo: $(ls -1t "$DESTINO"/contatos-*.sql.gz.age 2>/dev/null | head -1 | xargs -r basename)"
claros=$(find "$DESTINO" -maxdepth 1 -name 'contatos-*.sql.gz' | wc -l)
[ "$claros" -eq 0 ] || log "ATENCAO: $claros dumps ainda em claro em $DESTINO (rode criptografar-antigos.sh)"
exit $ruim
