from django.dispatch import Signal

# Enviado com os argumentos "user" e "kind" quando um consentimento é revogado.
consent_revoked = Signal()
