# API do FitCoach

Base: `/api/v1/`. Corpo e respostas em JSON. Autenticação:
`Authorization: Bearer <access>`. O token de acesso vale 15 minutos; o de
renovação vale 30 dias e é trocado a cada uso.

A referência de campos gerada pelo código fica em `/api/v1/docs/`.

## Erros

```json
{"error": {"code": "version_conflict", "message": "...", "details": {"current_version": 3}}}
```

| Status | Códigos |
|---|---|
| 400 | `validation_error`, `bad_request`, `invalid_password`, `invalid_token`, `invalid_reset_code`, `consent_required`, `consent_not_revocable`, `onboarding_incomplete`, `invalid_status_transition` |
| 401 | `not_authenticated`, `authentication_failed`, `token_not_valid` e demais falhas de autenticação |
| 404 | `not_found` (inclusive registros de outro usuário) |
| 409 | `account_exists`, `version_conflict`, `id_conflict` |
| 429 | `throttled` |

## Registros sincronizáveis

Perfil, planos, treinos, sessões e medidas têm `version`.

- `PATCH` exige a `version` conhecida. Se estiver desatualizada: 409.
- `DELETE` aceita `?version=` para a mesma conferência. A exclusão é lógica.
- `POST` aceita um `id` (UUID) criado pelo aplicativo. Reenviar o mesmo `id`
  retorna 409 `id_conflict`, sem duplicar.
- Listas aninhadas (`exercises`, `sets`) são substituídas por inteiro. A ordem
  é a posição na lista.

Listas paginadas: `?page=` e `?page_size=` (padrão 20, máximo 100).

## Endpoints

### Contas

| Método e rota | Corpo | Resposta |
|---|---|---|
| `GET health/` | | situação do serviço |
| `POST auth/register/` | `name`, `username`, `email`, `password`, `birth_date`, `accept_terms` | 201 `access`, `refresh`, `user` |
| `POST auth/login/` | `email`, `password` | `access`, `refresh`, `user` |
| `POST auth/refresh/` | `refresh` | novos `access` e `refresh` |
| `POST auth/logout/` | `refresh` | 204 |
| `POST auth/password-reset/` | `email` | mensagem igual para qualquer e-mail |
| `POST auth/password-reset/confirm/` | `email`, `code`, `new_password` | 204 |
| `POST auth/password-change/` | `current_password`, `new_password` | novos tokens |
| `GET account/` | | dados pessoais |
| `PATCH account/` | `name`, `username`, `email`, `birth_date`; trocar e-mail exige `current_password` | dados |
| `DELETE account/` | `password` | 204, exclusão definitiva |
| `GET account/consents/` | | lista de consentimentos |
| `POST account/consents/` | `kind`, `granted` | lista atualizada |

`kind`: `terms`, `privacy`, `health_data`, `ai_processing`.

### Perfil

| Método e rota | Corpo |
|---|---|
| `GET profile/` | |
| `PATCH profile/` | `version` e qualquer de: `birth_date`, `height_cm`, `weight_kg`, `goal`, `experience`, `days_per_week`, `session_minutes`, `equipment`, `limitations`, `preferences`, `complete_onboarding` |

`goal`: `hypertrophy`, `weight_loss`, `strength`, `conditioning`, `health`,
`maintenance`. `experience`: `beginner`, `intermediate`, `advanced`.
`limitations` exige o consentimento `health_data`.

### Exercícios

| Método e rota | Parâmetros |
|---|---|
| `GET exercises/` | `search`, `group`, `include_secondary`, `equipment`, `difficulty` |
| `GET exercises/{id}/` | |
| `GET exercises/categories/` | |
| `GET exercises/equipment/` | |

### Planos e treinos

| Método e rota | Corpo ou parâmetros |
|---|---|
| `GET`, `POST plans/` | `name`, `description`, `is_active` |
| `GET`, `PATCH`, `DELETE plans/{id}/` | exclusão mantém os treinos; `?delete_workouts=true` apaga junto |
| `GET`, `POST workouts/` | `name`, `notes`, `plan_id`, `weekdays` (0 = segunda), `order`, `exercises`; filtro `?plan_id=` |
| `GET`, `PATCH`, `DELETE workouts/{id}/` | |

```json
{
  "name": "Treino A",
  "weekdays": [0, 3],
  "exercises": [
    {"exercise_id": "UUID", "rest_seconds": 90,
     "sets": [{"reps_min": 8, "reps_max": 12, "load_kg": 40}]}
  ]
}
```

Cada série planejada usa repetições ou `duration_seconds`.

### Sessões (treino em execução)

| Método e rota | Corpo ou parâmetros |
|---|---|
| `GET sessions/` | `status`, `from`, `to` |
| `POST sessions/` | `workout_id`, `workout_name`, `status`, `started_at`, `ended_at`, `active_seconds`, `local_date`, `notes`, `exercises` |
| `GET`, `PATCH`, `DELETE sessions/{id}/` | |

- Com `workout_id` e sem `exercises`, a sessão copia o treino planejado.
- `status`: `in_progress`, `paused`, `completed`, `discarded`. Sessão encerrada
  não muda de estado, mas as séries podem ser corrigidas.
- Séries: `id`, `reps`, `load_kg`, `duration_seconds`, `is_completed`,
  `completed_at`. Envie os `id` recebidos para preservar o horário de conclusão.
- Pausa e salvamento automático são `PATCH` na mesma sessão.

### Evolução

| Método e rota | Corpo ou parâmetros |
|---|---|
| `GET progress/` | `today`: dados do painel |
| `POST progress/` | `weight_kg`, `measured_on`, `id` |
| `PATCH`, `DELETE progress/measurements/{id}/` | `version`, `weight_kg`, `measured_on` |
| `GET progress/history/` | `from`, `to` (padrão 12 semanas, máximo 2 anos), `exercise_id`, `compare` |

Volume é a soma de carga x repetições das séries concluídas. A estimativa de
carga máxima usa a fórmula de Epley, para séries de 1 a 12 repetições.
