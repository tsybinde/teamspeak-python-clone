import pytest
from django.db import IntegrityError

from apps.guilds.models import Channel, Membership
from tests.factories import (
    ChannelFactory,
    GuildFactory,
    InviteFactory,
    MembershipFactory,
    UserFactory,
)


@pytest.mark.django_db
def test_create_guild_channel_membership():
    owner = UserFactory()
    member = UserFactory()
    guild = GuildFactory(owner=owner)
    voice = ChannelFactory(guild=guild, name="Lobby", kind=Channel.Kind.VOICE)
    text = ChannelFactory(guild=guild, name="General", kind=Channel.Kind.TEXT)
    membership = MembershipFactory(user=member, guild=guild, nickname="nick")

    assert guild.owner == owner
    assert set(guild.channels.all()) == {voice, text}
    assert membership.nickname == "nick"
    assert list(member.memberships.all()) == [membership]


@pytest.mark.django_db
def test_membership_unique_user_guild():
    user = UserFactory()
    guild = GuildFactory()
    MembershipFactory(user=user, guild=guild)

    with pytest.raises(IntegrityError):
        MembershipFactory(user=user, guild=guild)


@pytest.mark.django_db
def test_guild_cascade_deletes_channels_and_memberships():
    guild = GuildFactory()
    ChannelFactory(guild=guild, name="Lobby")
    ChannelFactory(guild=guild, name="General", kind=Channel.Kind.TEXT)
    MembershipFactory(guild=guild)
    assert Channel.objects.filter(guild=guild).count() == 2

    guild.delete()

    assert not Channel.objects.filter(guild_id=guild.pk).exists()
    assert not Membership.objects.filter(guild_id=guild.pk).exists()


@pytest.mark.django_db
def test_channel_name_unique_among_root_channels():
    guild = GuildFactory()
    ChannelFactory(guild=guild, name="Lobby")

    with pytest.raises(IntegrityError):
        ChannelFactory(guild=guild, name="Lobby")


@pytest.mark.django_db
def test_child_channel_allows_same_name_as_other_parent():
    guild = GuildFactory()
    parent_a = ChannelFactory(guild=guild, name="Room A")
    parent_b = ChannelFactory(guild=guild, name="Room B")
    ChannelFactory(guild=guild, name="Sub", parent=parent_a)
    ChannelFactory(guild=guild, name="Sub", parent=parent_b)


@pytest.mark.django_db
def test_invite_create():
    invite = InviteFactory()
    assert invite.uses == 0
    assert invite.is_revoked is False
    assert invite.channel is None
