import pytest
from django.core.management import call_command

from apps.accounts.models import User
from apps.guilds.models import Channel, Guild, Membership


@pytest.mark.django_db
def test_bootstrap_idempotent():
    call_command("bootstrap")
    first_counts = (
        User.objects.count(),
        Guild.objects.count(),
        Channel.objects.count(),
        Membership.objects.count(),
    )

    call_command("bootstrap")

    second_counts = (
        User.objects.count(),
        Guild.objects.count(),
        Channel.objects.count(),
        Membership.objects.count(),
    )
    assert first_counts == second_counts
    assert first_counts == (1, 1, 2, 1)

    admin = User.objects.get(username="admin")
    assert admin.check_password("admin")
    assert admin.is_superuser is True
    guild = Guild.objects.get(slug="demo")
    assert guild.owner == admin
    assert set(guild.channels.values_list("name", "kind")) == {
        ("Lobby", "voice"),
        ("General", "text"),
    }
