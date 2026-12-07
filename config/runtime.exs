import Config

if config_env() != :test do
  config :nostrum,
    token: System.fetch_env!("DISCORD_TOKEN"),
    gateway_intents: [:guilds, :guild_messages, :direct_messages, :message_content],
    ffmpeg: nil
end
