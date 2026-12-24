import factory
from django.contrib.auth.hashers import make_password

from apps.accounts.models import User
from apps.guilds.models import Channel, Guild, Invite, Membership


class UserFactory(factory.django.DjangoModelFactory):
    class Meta:
        model = User

    username = factory.Sequence(lambda n: f"user{n}")
    email = factory.LazyAttribute(lambda obj: f"{obj.username}@example.local")
    password = factory.LazyFunction(lambda: make_password("test-pass-123"))


class GuildFactory(factory.django.DjangoModelFactory):
    class Meta:
        model = Guild

    name = factory.Sequence(lambda n: f"Guild {n}")
    slug = factory.Sequence(lambda n: f"guild-{n}")
    owner = factory.SubFactory(UserFactory)


class ChannelFactory(factory.django.DjangoModelFactory):
    class Meta:
        model = Channel

    guild = factory.SubFactory(GuildFactory)
    name = factory.Sequence(lambda n: f"Channel {n}")
    kind = Channel.Kind.VOICE


class MembershipFactory(factory.django.DjangoModelFactory):
    class Meta:
        model = Membership

    user = factory.SubFactory(UserFactory)
    guild = factory.SubFactory(GuildFactory)


class InviteFactory(factory.django.DjangoModelFactory):
    class Meta:
        model = Invite

    code = factory.Sequence(lambda n: f"invite{n:08d}")
    guild = factory.SubFactory(GuildFactory)
    created_by = factory.SubFactory(UserFactory)
