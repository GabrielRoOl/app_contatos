#!/data/data/com.termux/files/usr/bin/sh
# Roda a API em primeiro plano, com as variáveis do .env (token e senha ficam só nele).
cd "$HOME/contatos" || exit 1
set -a; . "$HOME/contatos/.env"; set +a
export SPRING_DATASOURCE_HIKARI_MAXIMUM_POOL_SIZE=3
# Só o nginx (127.0.0.1:8100) fala com a API: sem isso ela escutaria em todas as interfaces, inclusive a Wi-Fi.
export SERVER_ADDRESS=127.0.0.1
exec java -Xmx192m -Xss512k -XX:+UseSerialGC -Duser.timezone=America/Sao_Paulo \
  -jar "$HOME/contatos/contatos-api.jar"
