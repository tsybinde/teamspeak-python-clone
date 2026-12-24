from django.conf import settings
from django.db import models


class Guild(models.Model):
    name = models.CharField(max_length=100)
    slug = models.SlugField(max_length=100, unique=True)
    owner = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="owned_guilds",
    )
    description = models.TextField(blank=True, default="")
    max_users = models.PositiveIntegerField(default=100)
    icon = models.FileField(upload_to="guilds/icons/", blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    is_public = models.BooleanField(default=False)

    class Meta:
        ordering = ["id"]

    def __str__(self) -> str:
        return self.name


class Channel(models.Model):
    class Kind(models.TextChoices):
        VOICE = "voice", "Голосовой"
        TEXT = "text", "Текстовый"

    guild = models.ForeignKey(Guild, on_delete=models.CASCADE, related_name="channels")
    parent = models.ForeignKey(
        "self",
        on_delete=models.CASCADE,
        blank=True,
        null=True,
        related_name="children",
    )
    name = models.CharField(max_length=100)
    kind = models.CharField(max_length=10, choices=Kind.choices, default=Kind.VOICE)
    position = models.PositiveIntegerField(default=0)
    max_users = models.PositiveIntegerField(default=0)
    bitrate = models.PositiveIntegerField(default=64000)
    is_default = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["position", "id"]
        constraints = [
            models.UniqueConstraint(
                fields=["guild", "parent", "name"],
                name="uniq_channel_name_per_parent",
            ),
            models.UniqueConstraint(
                fields=["guild", "name"],
                condition=models.Q(parent__isnull=True),
                name="uniq_root_channel_name",
            ),
        ]
        indexes = [
            models.Index(
                fields=["guild", "parent", "position"],
                name="channel_guild_parent_pos_idx",
            ),
        ]

    def __str__(self) -> str:
        return self.name


class Membership(models.Model):
    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="memberships",
    )
    guild = models.ForeignKey(Guild, on_delete=models.CASCADE, related_name="memberships")
    nickname = models.CharField(max_length=100, blank=True, default="")
    joined_at = models.DateTimeField(auto_now_add=True)
    is_owner = models.BooleanField(default=False)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=["user", "guild"],
                name="uniq_membership_user_guild",
            ),
        ]

    def __str__(self) -> str:
        return f"{self.user} @ {self.guild}"


class Invite(models.Model):
    code = models.CharField(max_length=32, unique=True)
    guild = models.ForeignKey(Guild, on_delete=models.CASCADE, related_name="invites")
    channel = models.ForeignKey(
        Channel,
        on_delete=models.SET_NULL,
        blank=True,
        null=True,
        related_name="invites",
    )
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="created_invites",
    )
    expires_at = models.DateTimeField(blank=True, null=True)
    max_uses = models.PositiveIntegerField(default=0)
    uses = models.PositiveIntegerField(default=0)
    is_revoked = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["id"]

    def __str__(self) -> str:
        return f"{self.code} ({self.guild})"
