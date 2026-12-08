# Backups no PC

O timer baixa os dumps do celular-servidor e guarda em `~/backups-contatos` só a versão criptografada com `age`.
O PC precisa apenas da chave **pública**. Sem a chave **privada** (e a senha dela) os backups não abrem: não há recuperação.

## Chaves (uma vez)

```bash
sudo apt install age
```

```bash
age-keygen | age -p > ~/chave-backup-contatos.age
```

O `age-keygen` mostra `Public key: age1...` e o `age -p` pede a senha. Salve a chave pública:

```bash
mkdir -p ~/.config/contatos-backup
```

```bash
echo 'age1...' > ~/.config/contatos-backup/chave-publica.txt
```

Depois guarde `~/chave-backup-contatos.age` e a senha fora deste PC. A chave pública sozinha não abre nada.
Se o gerenciador de senhas não aceitar anexo, guarde numa nota o texto deste comando:

```bash
base64 -w0 ~/chave-backup-contatos.age; echo
```

Para recriar o arquivo a partir da nota (cole o texto quando pedir):

```bash
read -r -p "Cole o texto e aperte Enter: " t; echo "$t" | base64 -d > ~/chave-backup-contatos.age
```

## Instalar

```bash
deploy/pc/instalar.sh
```

## Dumps antigos em claro

Primeiro criptografa e confere, sem apagar nada:

```bash
deploy/pc/criptografar-antigos.sh ~/chave-backup-contatos.age
```

Se der `falhas: 0`, apague os originais (irreversível):

```bash
deploy/pc/criptografar-antigos.sh ~/chave-backup-contatos.age --apagar
```

Em disco sem criptografia, arquivo apagado ainda pode ser recuperável. A proteção completa é criptografar o disco.

## Restaurar

Num banco vazio, para não misturar com dados existentes (troque o nome do arquivo):

```bash
createdb contatos_restaurado
```

```bash
age -d -i ~/chave-backup-contatos.age ~/backups-contatos/contatos-AAAA-MM-DD-HH.sql.gz.age | gunzip | psql -v ON_ERROR_STOP=1 -d contatos_restaurado
```

O dump referencia o usuário dono do banco no celular: se ele não existir onde você restaurar, crie-o antes (`createuser`).
Depois de restaurar, apague a cópia da chave privada que tiver trazido para o PC.
