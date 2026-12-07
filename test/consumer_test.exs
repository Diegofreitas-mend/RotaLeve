defmodule MeuBot.ConsumerTest do
  use ExUnit.Case

  alias MeuBot.Consumer

  setup do
    on_exit(fn -> Application.delete_env(:meu_bot, :requisitar_http) end)
    :ok
  end

  test "consulta a hora UTC sem argumentos" do
    simular_http(fn url ->
      assert url == "https://utctime.app/api/now"
      resposta(%{"utc_iso" => "2026-12-07T14:32:27Z"})
    end)

    assert Consumer.despachar("!hora", 42, false) == "Hora UTC agora: 14:32."
  end

  test "consulta a moeda informada em reais" do
    simular_http(fn url ->
      assert url == "https://api.frankfurter.dev/v2/rate/USD/BRL"
      resposta(%{"rate" => 5.2, "date" => "2026-12-04"})
    end)

    assert Consumer.despachar("!cambio usd", 42, false) ==
             "1 USD = R$ 5,20 · Taxa de referência de 04/12/2026."
  end

  test "ordena os feriados públicos nacionais e exibe só os dois primeiros" do
    simular_http(fn url ->
      assert url == "https://nagerholidays.com/api/v4/Holidays/AT/2026"

      resposta([
        feriado("2026-05-01", "Labour Day"),
        feriado("2026-01-06", "Epiphany"),
        feriado("2026-01-02", "Estadual", false),
        feriado("2026-01-03", "Facultativo", true, ["Optional"]),
        feriado("2026-01-01", "New Year's Day")
      ])
    end)

    assert Consumer.despachar("!feriados at 2026", 42, false) ==
             "Feriados nacionais em AT (2026)\n01/01 · New Year's Day\n06/01 · Epiphany"
  end

  test "envia as coordenadas da primeira API à segunda e usa o horário local" do
    simular_http(fn url ->
      endereco = URI.parse(url)
      parametros = URI.decode_query(endereco.query)

      case endereco.host do
        "geocoding-api.open-meteo.com" ->
          assert parametros == %{"name" => "Fortaleza, Ceará", "count" => "1", "language" => "pt"}

          resposta(%{
            "results" => [
              %{
                "name" => "Fortaleza",
                "admin1" => "Ceará",
                "country" => "Brasil",
                "latitude" => -3.71722,
                "longitude" => -38.54306
              }
            ]
          })

        "api.sunrise-sunset.org" ->
          assert parametros == %{"lat" => "-3.71722", "lng" => "-38.54306"}

          resposta(%{
            "sunrise" => "2026-12-07T05:14:00-03:00",
            "sunset" => nil
          })
      end
    end)

    mensagem = Consumer.despachar("!sol Fortaleza, Ceará", 42, false)
    assert mensagem =~ "Fortaleza, Ceará, Brasil"
    assert mensagem =~ "Nascer do sol: 05:14 · Pôr do sol: não ocorre hoje"
    assert mensagem =~ "<https://sunrise-sunset.org>"
  end

  test "encerra a busca solar quando a cidade não é encontrada" do
    simular_http(fn url ->
      assert url =~ "geocoding-api.open-meteo.com"
      resposta(%{"generationtime_ms" => 0.2})
    end)

    assert Consumer.despachar("!sol Cidade inexistente", 42, false) =~ "Cidade não encontrada"
  end

  test "informa indisponibilidade em respostas HTTP ou JSON inválidas" do
    simular_http(fn
      "https://utctime.app/api/now" ->
        {:ok, %HTTPoison.Response{status_code: 200, body: "<html>Indisponível</html>"}}

      "https://api.frankfurter.dev/v2/rate/ZZZ/BRL" ->
        resposta(%{}, 404)

      "https://nagerholidays.com/api/v4/Holidays/AT/2026" ->
        {:error, %HTTPoison.Error{reason: :timeout}}
    end)

    assert Consumer.despachar("!hora", 42, false) =~ "Não consegui consultar"
    assert Consumer.despachar("!cambio ZZZ", 42, false) =~ "moeda não está disponível"
    assert Consumer.despachar("!feriados AT 2026", 42, false) =~ "Não consegui consultar"
  end

  test "valida a sintaxe e ignora comandos desconhecidos e mensagens de bots" do
    simular_http(fn _url -> flunk("Entradas inválidas não devem consultar as APIs") end)

    assert Consumer.despachar("!hora extra", 42, false) =~ "Use `!hora`"
    assert Consumer.despachar("!cambio USD BRL", 42, false) =~ "Use `!cambio"
    assert Consumer.despachar("!feriados AT", 42, false) =~ "Use `!feriados"
    assert Consumer.despachar("!sol", 42, false) =~ "Use `!sol"
    assert Consumer.despachar("!destino salvar Salvador", 42, false) =~ "mensagem direta"
    assert Consumer.despachar("!outro", 42, false) == :ignorar

    mensagem_bot = %{author: %{id: 42, bot: true}, channel_id: 123, content: "!hora", guild_id: 1}
    assert Consumer.handle_event({:MESSAGE_CREATE, mensagem_bot, nil}) == :ok
    assert Consumer.handle_event({:READY, %{}, nil}) == :noop
  end

  test "mostra a ajuda pela mesma rota dos outros comandos" do
    ajuda = Consumer.despachar("!help", 42, false)

    assert ajuda =~ "Comandos do RotaLeve"
    assert ajuda =~ "!destino ver"
  end

  defp simular_http(funcao) do
    Application.put_env(:meu_bot, :requisitar_http, fn url, _cabecalhos, _opcoes ->
      funcao.(url)
    end)
  end

  defp resposta(dados, codigo \\ 200) do
    {:ok, %HTTPoison.Response{status_code: codigo, body: Jason.encode!(dados)}}
  end

  defp feriado(data, nome, nacional? \\ true, tipos \\ ["Public"]) do
    %{"date" => data, "name" => nome, "nationalHoliday" => nacional?, "holidayTypes" => tipos}
  end
end
