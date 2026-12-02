from pathlib import Path

from django.core.management.base import BaseCommand, CommandError

from apps.exercises.catalog import CATALOG_PATH, CatalogError, load_catalog_file
from apps.exercises.services import import_catalog


class Command(BaseCommand):
    help = "Carrega ou atualiza o catálogo de exercícios."

    def add_arguments(self, parser):
        parser.add_argument("--file", type=Path, default=CATALOG_PATH)

    def handle(self, *args, **options):
        try:
            result = import_catalog(load_catalog_file(options["file"]))
        except (OSError, ValueError, CatalogError) as exc:
            raise CommandError(str(exc)) from exc
        self.stdout.write(
            self.style.SUCCESS(
                f"Criados: {result['created']} | atualizados: {result['updated']} | "
                f"sem mudança: {result['unchanged']}"
            )
        )
