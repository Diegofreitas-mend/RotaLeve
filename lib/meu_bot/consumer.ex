defmodule MeuBot.Consumer do
  @moduledoc "Recebe mensagens do Discord e despacha os comandos do RotaLeve."

  use Nostrum.Consumer
  require Logger

  alias MeuBot.Commands
  alias Nostrum.Api.Message

  @impl true
  def handle_event({:MESSAGE_CREATE, mensagem, _contexto}) do
    case mensagem do
      %{
        author: %{id: usuario, bot: bot},
        channel_id: canal,
        content: <<"!", _::binary>> = conteudo,
        guild_id: servidor
      }
      when bot != true ->
        responder(canal, despachar(conteudo, usuario, is_nil(servidor)))

      _ ->
        :ok
    end
  end

  def despachar(conteudo, usuario, mensagem_direta?) do
    conteudo
    |> separar_comando()
    |> executar(usuario, mensagem_direta?)
  end

  defp executar(["!hora"], _usuario, _mensagem_direta?), do: Commands.hora()

  defp executar(["!hora", _argumentos], _usuario, _mensagem_direta?), do: "Use `!hora`."

  defp executar(["!cambio", moeda], _usuario, _mensagem_direta?), do: Commands.cambio(moeda)

  defp executar(["!cambio"], _usuario, _mensagem_direta?), do: Commands.uso_cambio()

  defp executar(["!feriados", argumentos], _usuario, _mensagem_direta?) do
    case String.split(argumentos) do
      [pais, ano] -> Commands.feriados(pais, ano)
      _ -> Commands.uso_feriados()
    end
  end

  defp executar(["!feriados"], _usuario, _mensagem_direta?), do: Commands.uso_feriados()

  defp executar(["!sol", cidade], _usuario, _mensagem_direta?), do: Commands.sol(cidade)

  defp executar(["!sol"], _usuario, _mensagem_direta?), do: Commands.uso_sol()

  defp executar(["!destino" | _argumentos], _usuario, false) do
    "Use `!destino` em uma mensagem direta comigo."
  end

  defp executar(["!destino", argumentos], usuario, true) do
    case separar_comando(argumentos) do
      ["salvar", cidade] -> Commands.salvar_destino(usuario, cidade)
      ["ver"] -> Commands.ver_destino(usuario)
      _ -> uso_destino()
    end
  end

  defp executar(["!destino"], _usuario, true), do: uso_destino()

  defp executar(_partes, _usuario, _mensagem_direta?), do: :ignorar

  defp uso_destino, do: "Use `!destino salvar <cidade>` ou `!destino ver`."

  defp separar_comando(texto), do: texto |> String.trim() |> String.split(~r/\s+/u, parts: 2)

  defp responder(_canal, :ignorar), do: :ok

  defp responder(canal, resposta) do
    case Message.create(canal, content: resposta, allowed_mentions: :none) do
      {:ok, _mensagem} -> :ok
      {:error, _motivo} -> Logger.warning("Falha ao enviar uma resposta ao Discord.")
    end
  end
end
