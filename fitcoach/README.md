# FitCoach

Aplicativo de personal trainer com Inteligência Artificial: backend em Django
REST Framework e aplicativo móvel em Flutter, em pastas independentes.

## Situação atual

| Parte | Situação |
|---|---|
| Arquitetura e plano | Concluída |
| Backend: contas, perfil, exercícios, treinos, sessões, evolução | Código escrito, **ainda não executado** |
| Testes de lógica pura (34) | Executados e aprovados |
| Testes da API, migrações e endpoints | **Não executados** |
| Aplicativo Flutter, com funcionamento offline | Código escrito, **ainda não compilado** |
| Testes do aplicativo | Escritos, **não executados** |
| Integração entre aplicativo e backend | Conferida por leitura, **não executada** |
| Inteligência Artificial | Não iniciada |

O ambiente em que o código foi escrito não tinha Django nem Flutter, nem acesso
à rede para instalá-los. Nada que dependa deles deve ser considerado
funcionando até as verificações passarem.

## Verificar o backend

Requer Python 3.12 ou mais recente e acesso à internet.

```bash
cd backend
python scripts/verify.py
```

No Linux e no macOS o comando pode ser `python3`. O script cria o ambiente
virtual, instala as dependências, gera e aplica as migrações, carrega os 100
exercícios, roda os testes e a análise de código. A saída fica em
`backend/verificacao.log`. Se algo falhar, envie esse arquivo para correção.

Depois de aprovado:

1. Inclua no repositório os arquivos gerados em `apps/*/migrations/`.
2. Trave as versões: `.venv/bin/pip freeze > requirements/lock.txt`
   (Windows: `.venv\Scripts\pip freeze > requirements\lock.txt`).

O fluxo em `.github/workflows/backend.yml` repete a verificação no GitHub
Actions com SQLite e PostgreSQL 16.

## Aplicativo

Instruções em [`mobile/README.md`](mobile/README.md). Com o backend verificado e
em execução:

```bash
cd mobile
python3 tool/setup_platforms.py
flutter pub get
dart run build_runner build
flutter analyze
flutter test
flutter run
```

## Executar o servidor

```bash
cd backend
source .venv/bin/activate          # Windows: .venv\Scripts\activate
python manage.py createsuperuser   # opcional, para o painel /admin/
python manage.py runserver
```

- API: <http://127.0.0.1:8000/api/v1/health/>
- Documentação interativa: <http://127.0.0.1:8000/api/v1/docs/>
- No emulador Android o computador é `http://10.0.2.2:8000`. Para aceitar a
  conexão, use `python manage.py runserver 0.0.0.0:8000` somente em rede
  confiável.

Em desenvolvimento, o código de recuperação de senha aparece no terminal.

## Configuração

Copie `backend/.env.example` para `backend/.env`. Sem esse arquivo, o ambiente
de desenvolvimento usa SQLite e uma chave insegura própria para testes locais.

Produção (`config.settings.prod`) exige chave secreta com 50 ou mais
caracteres, hosts permitidos, PostgreSQL e servidor de e-mail:

```bash
export DJANGO_SETTINGS_MODULE=config.settings.prod
pip install -r requirements.txt
python manage.py migrate
python manage.py load_catalog
python manage.py collectstatic --noinput
gunicorn config.wsgi:application
```

Os arquivos estáticos do painel administrativo precisam ser servidos pelo
proxy reverso.

## Estrutura

```
backend/
  config/            configurações por ambiente e rotas
  apps/core/         erros, paginação, versão de registros, logs
  apps/accounts/     cadastro, login, tokens, senha, consentimentos
  apps/profiles/     avaliação inicial
  apps/exercises/    catálogo, busca e filtros
  apps/workouts/     planos, treinos e sessões
  apps/progress/     peso, painel e histórico
  scripts/verify.py  verificação completa
mobile/
  lib/               aplicativo (core, domain, data, features)
  test/              testes do aplicativo
  tool/              configuração de Android e iOS
docs/api.md          referência dos endpoints
```

Em cada app, `services.py` grava, `selectors.py` consulta e `views.py` só
recebe e responde.

## Pendências conhecidas

- Executar a verificação e corrigir o que ela apontar.
- Revisão do catálogo de exercícios por profissional de Educação Física.
- Imagens dos exercícios: nenhuma incluída, por falta de mídia com direito de
  uso confirmado.
- Textos de termos de uso e política de privacidade (versão marcada como
  rascunho) e revisão jurídica sobre a LGPD.
- Idade mínima de 18 anos definida no plano.
- O pedido de recuperação de senha envia o e-mail durante a requisição. A
  diferença de tempo pode indicar se um e-mail existe; antes de publicar, mover
  o envio para uma fila.
- O cadastro informa quando um e-mail já está em uso (protegido por limite de
  tentativas).
- Definir `CACHE_URL` (Redis) em produção, para o limite de requisições valer
  entre processos.
- Página web para pedido de exclusão de conta, exigida pelas lojas (etapa de
  publicação).
- O servidor recusa sessão de um treino já excluído; o aplicativo a reenvia sem
  o vínculo com o treino.
- Compilar o aplicativo, corrigir o que aparecer e testar em aparelho.
- A sincronização usa as rotas REST comuns, sem rotas próprias com cursor.
- Pesquisa de exercícios considera nome e descrição, não o nome do grupo
  muscular (há filtro próprio para o grupo).

## Aviso

O aplicativo não diagnostica doenças, não prescreve tratamentos e não substitui
profissionais de saúde e de Educação Física.
