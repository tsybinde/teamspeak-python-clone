from django.conf import settings
from django.core.management.base import BaseCommand, CommandError

from apps.accounts.models import User
from apps.guilds.models import Channel, Guild, Membership

DEFAULT_GUILD_SLUG = "demo"
DEFAULT_GUILD_NAME = "Demo Server"
DEFAULT_CHANNELS = (
    {"name": "Lobby", "kind": Channel.Kind.VOICE, "position": 0, "is_default": True},
    {"name": "General", "kind": Channel.Kind.TEXT, "position": 1, "is_default": False},
)


class Command(BaseCommand):
    help = "Создаёт dev-данные: admin, демо-сервер и каналы Lobby/General (идемпотентно)."

    def add_arguments(self, parser):
        parser.add_argument("--username", default="admin")
        parser.add_argument("--password", default="admin")
        parser.add_argument("--email", default="admin@example.local")
        parser.add_argument("--guild-slug", default=DEFAULT_GUILD_SLUG)

    def handle(self, *args, **options):
        if not settings.ALLOW_DEV_BOOTSTRAP:
            raise CommandError(
                "bootstrap отключён: ALLOW_DEV_BOOTSTRAP=False (не для production)."
            )

        username = options["username"]
        user, created = User.objects.get_or_create(
            username=username,
            defaults={
                "email": options["email"],
                "is_staff": True,
                "is_superuser": True,
                "is_server_admin": True,
            },
        )
        if created:
            user.set_password(options["password"])
            user.save(update_fields=["password"])

        guild, _ = Guild.objects.get_or_create(
            slug=options["guild_slug"],
            defaults={
                "name": DEFAULT_GUILD_NAME,
                "owner": user,
                "description": "Демо-сервер для разработки",
                "is_public": True,
            },
        )
        Membership.objects.get_or_create(
            user=user,
            guild=guild,
            defaults={"is_owner": True, "nickname": username},
        )
        for channel_data in DEFAULT_CHANNELS:
            Channel.objects.get_or_create(
                guild=guild,
                parent=None,
                name=channel_data["name"],
                defaults={
                    "kind": channel_data["kind"],
                    "position": channel_data["position"],
                    "is_default": channel_data["is_default"],
                },
            )

        self.stdout.write(
            self.style.SUCCESS(
                f"bootstrap: user={username}, guild={guild.slug}, "
                f"channels={Channel.objects.filter(guild=guild).count()}"
            )
        )
