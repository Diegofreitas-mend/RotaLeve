defmodule MeuBot.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_tipo, _argumentos) do
    filhos = [MeuBot.Store, MeuBot.Consumer]
    opcoes = [strategy: :one_for_one, name: MeuBot.Supervisor]
    Supervisor.start_link(filhos, opcoes)
  end
end
