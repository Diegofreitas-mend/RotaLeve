defmodule MeuBot.StoreTest do
  use ExUnit.Case

  alias MeuBot.Consumer
  alias MeuBot.Store

  @moduletag :tmp_dir

  test "associa o destino ao autor, substitui o anterior e restaura o JSON", %{tmp_dir: pasta} do
    caminho = Path.join([pasta, "dados", "destinos.json"])
    start_supervised!({Store, caminho: caminho})

    assert Consumer.despachar("!destino ver", 42, true) =~ "ainda não salvou"
    refute File.exists?(caminho)

    assert Consumer.despachar("!destino   salvar São Luís", 42, true) ==
             "Destino salvo: São Luís."

    assert Consumer.despachar("!destino salvar Salvador", 42, true) == "Destino salvo: Salvador."
    assert Consumer.despachar("!destino salvar Recife", 52, true) == "Destino salvo: Recife."

    assert caminho |> File.read!() |> Jason.decode!() == %{"42" => "Salvador", "52" => "Recife"}

    stop_supervised!(Store)
    start_supervised!({Store, caminho: caminho})

    assert Consumer.despachar("!destino ver", 42, true) == "Seu destino é Salvador."
    assert Consumer.despachar("!destino ver", 52, true) == "Seu destino é Recife."
    assert Consumer.despachar("!destino ver", 62, true) =~ "ainda não salvou"
  end

  test "mantém o estado e o arquivo anterior se a gravação falhar", %{tmp_dir: pasta} do
    caminho = Path.join(pasta, "destinos.json")
    start_supervised!({Store, caminho: caminho})
    assert :ok = Store.salvar(42, "Recife")
    arquivo_anterior = File.read!(caminho)
    File.mkdir!(caminho <> ".tmp")

    assert Consumer.despachar("!destino salvar Salvador", 42, true) =~ "Não consegui salvar"
    assert Store.consultar(42) == {:ok, "Recife"}
    assert File.read!(caminho) == arquivo_anterior
  end

  test "preserva o arquivo existente se o JSON estiver inválido", %{tmp_dir: pasta} do
    caminho = Path.join(pasta, "destinos.json")
    File.write!(caminho, "{inválido")

    assert GenServer.start(Store, caminho) == {:error, {:arquivo_destinos, :json_invalido}}
    assert File.read!(caminho) == "{inválido"
  end
end
