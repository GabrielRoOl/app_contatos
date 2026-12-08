# App Contatos

PWA de uso pessoal para registrar pessoas por data e turno, marcar se cada uma **foi** ou **não foi** e enviar a lista numerada pelo WhatsApp:

```
1. Ana Souza
2. Carla Mendes
3. Elisa Prado
```

Funciona sem internet, instala na tela inicial do Android e roda em um servidor próprio: um celular com Termux.

## Funcionalidades

- Cadastro com nome, data e turno (manhã ou tarde).
- Marcação de presença: foi, não foi ou pendente.
- Lista agrupada por dia, semana ou mês.
- Filtros por período e por resultado.
- Envio da lista filtrada pelo WhatsApp ou cópia para a área de transferência.
- Edição e exclusão, com "Desfazer" após excluir.
- Uso offline, com sincronização quando a rede volta.

## Tecnologias

| Parte | O que usa |
|---|---|
| Front | React 18, TypeScript, Vite, vite-plugin-pwa, IndexedDB, Vitest |
| API | Java 21, Spring Boot 3.5, JdbcClient, Flyway, JUnit |
| Banco | PostgreSQL em produção, H2 nos testes |
| Servidor | Android com Termux, nginx, Cloudflare Tunnel |
| Backup | `pg_dump`, `age`, timer do systemd |

## Como funciona

```
Celular do usuário (PWA + IndexedDB)
            │ HTTPS
            ▼
     Cloudflare Tunnel
            │
            ▼
Celular-servidor (Termux)
   nginx :8100 ──► arquivos da PWA
       └── /api ──► Spring Boot :3333 ──► PostgreSQL :5431
                                              │ dump a cada 6 h
                                              ▼
                              PC: baixa e criptografa com age
```

**Offline primeiro.** A tela grava no IndexedDB e coloca a operação em uma fila. Com rede, o app envia a fila (`POST /sync`) e depois busca o que mudou (`GET /sync?desde=`).

**Conflitos.** Para a presença, vale a última alteração recebida. Para nome, data e turno, a API compara a versão do registro.

**Duplicidade.** A mesma pessoa não entra duas vezes no mesmo dia e turno. A comparação ignora maiúsculas, acentos e espaços repetidos, e é garantida no serviço e por um índice único no PostgreSQL.

**Exclusão.** É lógica, o que permite desfazer e sincronizar. Registros excluídos há mais de 30 dias são apagados de vez.

## Segurança

- Todas as rotas exigem token Bearer, exceto `GET /api/v1/saude`.
- A API não inicia com token curto (menos de 32 caracteres) ou com o valor de exemplo.
- Cinco tokens errados do mesmo IP bloqueiam o acesso por 10 minutos (HTTP 429).
- A API escuta apenas em `127.0.0.1`, atrás do nginx.
- CORS restrito à origem da aplicação e cabeçalhos de segurança no nginx.
- Backups guardados no PC somente criptografados.

O app é de um único usuário: quem tem o token acessa todos os dados.

## Rodando localmente

Requisitos: Java 21, Maven, Node 18 ou superior e Docker.

1. Crie os arquivos de ambiente:

```bash
cp .env.example .env
```

```bash
cp web/.env.example web/.env
```

2. No `.env`, defina `POSTGRES_PASSWORD` e um `API_TOKEN` gerado assim:

```bash
openssl rand -hex 32
```

3. Suba o banco (se a porta 5432 já estiver em uso, mude `POSTGRES_PORT` no `.env`):

```bash
docker compose up -d postgres
```

4. Em um terminal, a API (porta 3333):

```bash
cd api && mvn spring-boot:run
```

5. Em outro, o front (porta 5173):

```bash
cd web && npm install && npm run dev
```

Abra `http://localhost:5173` e cole o `API_TOKEN` na tela de conectar.

Para abrir o front em outro aparelho da rede existe `npm run dev:rede`. Use apenas em rede confiável. A API continua restrita ao próprio computador, a menos que você defina `SERVER_ADDRESS`.

## Testes

```bash
cd api && mvn test
```

```bash
cd web && npm test
```

```bash
cd web && npm run build
```

Os testes da API usam H2, que não tem índice único parcial. A regra de duplicidade é testada pelo serviço, não pelo índice do PostgreSQL.

## API

Prefixo `/api/v1`. Contrato completo em [`api/openapi.yaml`](api/openapi.yaml).

| Método | Rota | O que faz |
|---|---|---|
| GET | `/saude` | Verifica API e banco (pública) |
| GET | `/pessoas` | Lista, com filtros `de`, `ate` e `status` |
| POST | `/pessoas` | Cria (o `id` vem do cliente) |
| PATCH | `/pessoas/{id}` | Altera |
| DELETE | `/pessoas/{id}` | Exclui (exclusão lógica) |
| POST | `/pessoas/{id}/restaurar` | Desfaz a exclusão |
| GET | `/sync` | Alterações desde um instante |
| POST | `/sync` | Envia a fila offline em lote |

## Hospedagem no Termux

Os scripts estão em [`deploy/`](deploy) e refletem um ambiente específico. Revise caminhos e portas antes de usar em outro aparelho.

**No celular-servidor** é preciso ter:

- Termux e Termux:Boot (versões do F-Droid).
- Pacotes `openjdk-21`, `postgresql`, `nginx`, `tmux`, `openssh`, `rsync` e `cloudflared`.
- Um cluster PostgreSQL já inicializado e rodando, na porta 5431.
- O nginx incluindo `~/contatos/nginx-contatos.conf`.
- Um túnel da Cloudflare apontando o seu domínio para `127.0.0.1:8100`, com **Always Use HTTPS** ligado.

**No PC**, com um host SSH configurado para o aparelho (o padrão dos scripts é `celular-wifi`):

1. Compile e envie a API e a PWA:

```bash
deploy/publicar.sh celular-wifi
```

2. Na primeira vez, crie o banco e o `.env` do servidor:

```bash
ssh celular-wifi 'bash ~/contatos/banco.sh seu-dominio.exemplo'
```

3. Inicie ou reinicie:

```bash
ssh celular-wifi '~/contatos/contatos.sh restart'
```

O token para conectar o app é o `API_TOKEN` gravado em `~/contatos/.env`, no celular-servidor.

`contatos.sh` aceita `start`, `stop`, `restart` e `status`. O arquivo `40-contatos` sobe tudo quando o aparelho reinicia.

Para o Android não encerrar o Termux, desative a otimização de bateria para ele e mantenha o aparelho na tomada.

## Backup

- O celular-servidor gera um dump a cada 6 horas e guarda os últimos 7 dias.
- O PC busca os dumps de hora em hora, criptografa com `age` e guarda 90 dias.
- Sem a chave privada e a senha dela, os backups não podem ser abertos.

Instalação, chaves e restauração: [`deploy/pc/LEIA-ME.md`](deploy/pc/LEIA-ME.md).

## Estrutura

```
api/      API REST (Spring Boot)
web/      PWA (React + Vite)
deploy/   scripts do servidor e do backup
design/   cores, tipografia e protótipo de referência
```
