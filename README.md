# FitCoach — aplicativo (Flutter)

> **Situação:** o código foi escrito, mas **ainda não foi compilado, analisado nem testado**.
> O ambiente em que foi produzido não tinha Flutter. Espere ajustes na primeira compilação.

## Requisitos

- Flutter 3.50 ou mais novo (Dart 3.14)
- Python 3 (só para o script de configuração)
- Android Studio para Android; macOS com Xcode para iOS
- Backend em execução (veja `../backend/`)

## Primeira execução

Dentro de `mobile/`:

```bash
python3 tool/setup_platforms.py     # cria android/ e ios/ (no Windows: python)
flutter pub get
dart run build_runner build         # gera lib/core/db/database.g.dart
flutter analyze
flutter test
flutter run
```

Rode `build_runner` de novo sempre que mudar `lib/core/db/database.dart`.

## Endereço da API

Nenhum segredo fica no aplicativo. Só o endereço da API é definido na compilação:

| Onde o app roda | Valor |
| --- | --- |
| Emulador Android (padrão) | `http://10.0.2.2:8000/api/v1/` |
| Simulador iOS | `http://127.0.0.1:8000/api/v1/` |
| Celular na mesma rede | `http://IP-DO-COMPUTADOR:8000/api/v1/` |
| Produção | `https://seu-dominio/api/v1/` |

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.0.10:8000/api/v1/
```

No celular, inicie o backend com `python manage.py runserver 0.0.0.0:8000` e inclua o IP em
`DJANGO_ALLOWED_HOSTS`. HTTP só é aceito no Android em modo de desenvolvimento e, no iOS, na
rede local. A versão de loja exige HTTPS.

## Sem Flutter no computador

O workflow `.github/workflows/mobile.yml` configura, analisa, testa e gera um APK de teste no
GitHub Actions. Em *Actions → Aplicativo → Run workflow*, informe o endereço da API e baixe o
arquivo `fitcoach-debug-apk`.

## Organização

```
lib/
  core/      rede, banco local, sincronização, tema
  domain/    modelos e cálculos (sem interface)
  data/      catálogo e perfil guardados no aparelho
  features/  telas por assunto
  providers.dart, router.dart, app.dart, main.dart
test/        testes automatizados
tool/        configuração das plataformas
```

## Funcionamento offline

- Treinos, sessões e pesos são gravados primeiro no aparelho.
- O envio acontece ao entrar, após gravar, ao voltar ao app e a cada minuto com ele aberto.
- Um treino em execução é enviado quando pausado ou finalizado.
- Identificadores são criados no aparelho, o que evita duplicar ao reenviar.
- Em conflito, as duas versões ficam guardadas até você escolher na tela de sincronização.
- Falhas de rede não apagam nada. **Sair da conta apaga os dados do aparelho**, após aviso.
- O primeiro acesso, a edição do perfil e as ações de conta precisam de internet.

## Ainda não existe

- Inteligência Artificial (o backend dessa parte também não foi criado)
- Telas para criar e gerenciar planos de treino (o app apenas os recebe)
- Sincronização com o app fechado e aviso do descanso em segundo plano
- Fontes próprias, ícone e tela de abertura definitivos
- Texto dos termos de uso e da política de privacidade
- Assinatura e publicação nas lojas
