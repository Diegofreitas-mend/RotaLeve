defmodule MeuBot.Store do
  @moduledoc "Guarda um destino por usuário do Discord em um arquivo JSON local."

  use GenServer

  @caminho_padrao "dados/destinos.json"

  def start_link(opcoes) do
    caminho = Keyword.get(opcoes, :caminho, @caminho_padrao)
    nome = Keyword.get(opcoes, :name, __MODULE__)
    GenServer.start_link(__MODULE__, Path.expand(caminho), name: nome)
  end

  def salvar(usuario, cidade, servidor \\ __MODULE__) do
    GenServer.call(servidor, {:salvar, to_string(usuario), cidade})
  end

  def consultar(usuario, servidor \\ __MODULE__) do
    GenServer.call(servidor, {:consultar, to_string(usuario)})
  end

  @impl true
  def init(caminho) do
    case carregar(caminho) do
      {:ok, destinos} -> {:ok, %{caminho: caminho, destinos: destinos}}
      {:error, motivo} -> {:stop, {:arquivo_destinos, motivo}}
    end
  end

  @impl true
  def handle_call({:consultar, usuario}, _origem, estado) do
    {:reply, Map.fetch(estado.destinos, usuario), estado}
  end

  def handle_call({:salvar, usuario, cidade}, _origem, estado) do
    destinos = Map.put(estado.destinos, usuario, cidade)

    case gravar(estado.caminho, destinos) do
      :ok -> {:reply, :ok, %{estado | destinos: destinos}}
      {:error, motivo} -> {:reply, {:error, motivo}, estado}
    end
  end

  defp carregar(caminho) do
    case File.read(caminho) do
      {:ok, conteudo} -> decodificar(conteudo)
      {:error, :enoent} -> {:ok, %{}}
      {:error, motivo} -> {:error, motivo}
    end
  end

  defp decodificar(conteudo) do
    case Jason.decode(conteudo) do
      {:ok, destinos} when is_map(destinos) ->
        if Enum.all?(destinos, fn {_usuario, cidade} -> is_binary(cidade) end) do
          {:ok, destinos}
        else
          {:error, :formato_invalido}
        end

      {:ok, _outro_formato} ->
        {:error, :formato_invalido}

      {:error, _motivo} ->
        {:error, :json_invalido}
    end
  end

  defp gravar(caminho, destinos) do
    temporario = caminho <> ".tmp"

    # Substitui o arquivo definitivo só depois que o novo JSON foi gravado.
    with {:ok, json} <- Jason.encode(destinos),
         :ok <- File.mkdir_p(Path.dirname(caminho)),
         :ok <- File.write(temporario, json, [:sync]),
         :ok <- File.rename(temporario, caminho) do
      :ok
    else
      {:error, motivo} ->
        File.rm(temporario)
        {:error, motivo}
    end
  end
end
