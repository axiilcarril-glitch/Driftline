# Getting Driftline's messages on your Discord server

(En français : [discord-webhooks-fr.md](discord-webhooks-fr.md).)

## What is a webhook?

A **webhook** is a **secret address** that lets Driftline post messages in **one channel** of your Discord server.

- One webhook = one channel.
- Anyone who knows the address can post in that channel. **Never share it**: don't paste it in a message or show it in a screenshot.
- Driftline keeps it hidden. It never appears in its logs.

## The plan

Make **one channel per kind of message**, then one webhook in each:

| Channel | What Driftline posts there | Box to tick in Driftline |
|---|---|---|
| `#merchants` | Mari, Jester, Rin… arriving, and what was bought or sold | **Merchants** |
| `#screenshots` | A picture of your inventory and auras, now and then | **Screenshots** |
| `#auras` | New auras from the chat's Server tab, every few minutes | **Auras** |
| `#errors` | When the macro stops or runs into a problem | **Errors** |

You can also put everything in one channel: a single webhook with every box ticked.

## Step 1: make the channels

On your server:

1. Click the **+** next to "Text Channels".
2. Pick **Text**, type the name (`merchants`), then **Create Channel**.
3. Do the same for `screenshots` and `errors`.

## Step 2: make a webhook in a channel

For `#merchants`:

1. Hover the channel and click the **gear** ("Edit Channel").
2. Open **Integrations**.
3. Click **Webhooks**, then **New Webhook**.
4. Discord makes a webhook called "Captain Hook" or "Spidey Bot". You can rename it **Driftline**.
5. Click **Copy Webhook URL**. The address is now copied, like with Cmd + C.
6. Click **Save Changes** at the bottom.

## Step 3: paste it in Driftline

1. Open Driftline, **Settings** tab, **Discord webhooks** section.
2. In **Name**, type the channel's name (`merchants`).
3. Click **Paste webhook URL** and paste with **Cmd + V**.
4. Click **Add**.
5. Under the new webhook, keep only the right box ticked. For `merchants`, that's **Merchants** only, so untick **Biomes**: biome messages will come in a later version of this guide.
6. Click **Send test**. A "test" message should appear in the channel on Discord. If it does, you're done ✅.

Repeat steps 2 and 3 for `screenshots`, `auras` and `errors`, ticking the box from the table each time.

For pictures, also pick how often to send them: **Extras** tab, **Discord captures**.

For new auras, pick how often to look: **Extras** tab, **New auras on Discord**. Turn off the **Global** messages in the Roblox chat yourself, so only your server's auras show.

## If it doesn't work

- **"Send test" shows an error in red:** the address is probably incomplete. Delete the webhook (trash can) and paste the URL from Discord again.
- **The address leaked** (someone saw it): in Discord, go to the channel → Integrations → Webhooks, **delete** that webhook and make a new one. The old address stops working.
