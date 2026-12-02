"""Atalhos para validar corpo e parâmetros de uma requisição."""


def _validate(serializer_class, data) -> dict:
    serializer = serializer_class(data=data)
    serializer.is_valid(raise_exception=True)
    return serializer.validated_data


def validated_body(serializer_class, request) -> dict:
    return _validate(serializer_class, request.data)


def validated_query(serializer_class, request) -> dict:
    return _validate(serializer_class, request.query_params)
