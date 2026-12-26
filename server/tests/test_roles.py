"""Tests the order of roles and what the builder role may and may not do."""

import unittest
from unittest import mock

from server import admin
from server.accounts.roles import ROLES, rank
from server.tests.support import PASSWORD, ServerCase


class RoleTest(ServerCase):
    def test_roles_rise_in_order(self):
        self.assertEqual(ROLES, ("player", "builder", "mod", "admin"))
        self.assertEqual([rank(role) for role in ROLES], [0, 1, 2, 3])
        self.assertEqual(rank("wizard"), rank("player"))

    async def test_builder_is_not_a_moderator(self):
        builder, welcome = await self.join("Builder_One", "builder")
        victim, _ = await self.join("Second_One")
        self.assertEqual(welcome["you"]["role"], "builder")
        self.assertEqual(await self.command(builder, "/help"), "Commands: /help, /players, /home")
        for text in ("/kick Second_One", "/ban Second_One", "/mute Second_One", "/announce x"):
            self.assertEqual(await self.command(builder, text), "Unknown command. Try /help.")
        self.assertEqual(len(self.state.world.players), 2)

    async def test_moderators_outrank_builders(self):
        mod, _ = await self.join("Mod_One", "mod")
        builder, _ = await self.join("Builder_One", "builder")
        self.assertEqual(await self.command(mod, "/mute Builder_One 5"),
                         "Muted Builder_One for 5 minutes.")
        self.assertEqual(await self.command(mod, "/kick Builder_One"), "Kicked Builder_One.")
        self.assertTrue(await builder.is_closed())

    async def test_builder_name_is_reserved_and_the_role_can_be_set(self):
        body = {"name": "Builder", "password": PASSWORD}
        await self.post(self.client(), "/api/register", body, 409)
        await self.register("First_One")
        with mock.patch("builtins.print"):
            admin.main(["role", "First_One", "builder"], self.folders)
        self.assertEqual(self.state.accounts.by_name("First_One")["role"], "builder")
        data = await self.post(self.client(), "/api/login",
                               {"name": "First_One", "password": PASSWORD})
        self.assertEqual(data["role"], "builder")


if __name__ == "__main__":
    unittest.main()
