defmodule MeuBot.Commands do
  @moduledoc "Consulta as APIs externas e monta as respostas do bot."

  alias MeuBot.Store

  @url_hora "https://utctime.app/api/now"
  @url_cambio "https://api.frankfurter.dev/v2/rate"
  @url_feriados "https://nagerholidays.com/api/v4/Holidays"
  @url_cidades "https://geocoding-api.open-meteo.com/v1/search"
  @url_sol "https://api.sunrise-sunset.org/v2"
  @cabecalhos_http [{"Accept", "application/json"}, {"User-Agent", "RotaLeve/0.1"}]
  @opcoes_http [timeout: 5_000, recv_timeout: 5_000]

  def hora do
    with {:ok, %{"utc_iso" => data_hora}} when is_binary(data_hora) <- consultar_json(@url_hora),
         {:ok, horario} <- extrair_horario(data_hora) do
      "Hora UTC agora: #{horario}."
    else
      _ -> "Não consegui consultar a hora UTC agora."
    end
  end

  def cambio(moeda) do
    codigo = String.upcase(moeda)

    if Regex.match?(~r/\A[A-Z]{3}\z/, codigo) and codigo != "BRL" do
      consultar_cambio(codigo)
    else
      uso_cambio()
    end
  end

  def uso_cambio, do: "Use `!cambio <moeda estrangeira>`. Exemplo: `!cambio USD`."

  def feriados(pais, ano) do
    codigo = String.upcase(pais)

    if Regex.match?(~r/\A[A-Z]{2}\z/, codigo) and Regex.match?(~r/\A[0-9]{4}\z/, ano) and
         ano != "0000" do
      consultar_feriados(codigo, ano)
    else
      uso_feriados()
    end
  end

  def uso_feriados, do: "Use `!feriados <país> <ano>`. Exemplo: `!feriados AT 2026`."

  def sol(cidade) do
    if String.length(cidade) in 2..100 do
      consultar_sol(cidade)
    else
      uso_sol()
    end
  end

  def uso_sol, do: "Use `!sol <cidade>`. Exemplo: `!sol Fortaleza, Ceará`."

  def salvar_destino(usuario, cidade) do
    if String.length(cidade) in 1..80 do
      case Store.salvar(usuario, cidade) do
        :ok -> "Destino salvo: #{cidade}."
        {:error, _motivo} -> "Não consegui salvar seu destino. Tente novamente."
      end
    else
      "Informe um destino de até 80 caracteres."
    end
  end

  def ver_destino(usuario) do
    case Store.consultar(usuario) do
      {:ok, cidade} -> "Seu destino é #{cidade}."
      :error -> "Você ainda não salvou um destino. Use `!destino salvar <cidade>`."
    end
  end

  defp consultar_cambio(codigo) do
    with {:ok, %{"rate" => taxa, "date" => data}} when is_number(taxa) and is_binary(data) <-
           consultar_json("#{@url_cambio}/#{codigo}/BRL"),
         {:ok, data_cambio} <- Date.from_iso8601(data) do
      casas_decimais = if taxa < 0.01, do: 8, else: 2
      valor = :erlang.float_to_binary(taxa * 1.0, decimals: casas_decimais)
      valor_em_reais = String.replace(valor, ".", ",")
      "1 #{codigo} = R$ #{valor_em_reais} · Taxa de referência de #{data_br(data_cambio)}."
    else
      {:error, {:http, codigo_http}} when codigo_http in [400, 404, 422] ->
        "Essa moeda não está disponível para consulta."

      _ ->
        "Não consegui consultar o câmbio agora."
    end
  end

  defp consultar_feriados(pais, ano) do
    case consultar_json("#{@url_feriados}/#{pais}/#{ano}") do
      {:ok, feriados} when is_list(feriados) ->
        linhas =
          feriados
          |> Enum.flat_map(&ler_feriado_nacional/1)
          |> Enum.sort_by(fn {data, _nome} -> Date.to_iso8601(data) end)
          |> Enum.take(2)
          |> Enum.map(fn {data, nome} -> "#{Calendar.strftime(data, "%d/%m")} · #{nome}" end)

        case linhas do
          [] -> "Nenhum feriado nacional encontrado em #{pais} para #{ano}."
          _ -> Enum.join(["Feriados nacionais em #{pais} (#{ano})" | linhas], "\n")
        end

      {:error, {:http, codigo_http}} when codigo_http in [400, 404, 422] ->
        "Esse país ou ano não está disponível para consulta."

      _ ->
        "Não consegui consultar os feriados agora."
    end
  end

  defp ler_feriado_nacional(%{
         "nationalHoliday" => true,
         "holidayTypes" => tipos,
         "date" => data,
         "name" => nome
       })
       when is_list(tipos) and is_binary(data) and is_binary(nome) do
    with true <- "Public" in tipos,
         {:ok, dia} <- Date.from_iso8601(data) do
      [{dia, nome}]
    else
      _ -> []
    end
  end

  defp ler_feriado_nacional(_feriado), do: []

  defp consultar_sol(cidade) do
    with {:ok, local} <- encontrar_cidade(cidade),
         consulta = URI.encode_query(lat: local["latitude"], lng: local["longitude"]),
         {:ok, %{"sunrise" => nascer, "sunset" => por}} <-
           consultar_json("#{@url_sol}?#{consulta}"),
         {:ok, hora_nascer} <- extrair_horario(nascer),
         {:ok, hora_por} <- extrair_horario(por) do
      nome_local =
        [local["name"], local["admin1"], local["country"]]
        |> Enum.filter(&is_binary/1)
        |> Enum.uniq()
        |> Enum.join(", ")

      Enum.join(
        [
          "#{nome_local} · Horário local de hoje",
          "Nascer do sol: #{hora_nascer} · Pôr do sol: #{hora_por}",
          "Horários: <https://sunrise-sunset.org> · Localização: Open-Meteo e GeoNames."
        ],
        "\n"
      )
    else
      {:error, :cidade_inexistente} -> "Cidade não encontrada. Tente incluir o estado ou país."
      _ -> "Não consegui consultar os horários do sol agora."
    end
  end

  defp encontrar_cidade(cidade) do
    consulta = URI.encode_query(name: cidade, count: 1, language: "pt")

    with {:ok, dados} when is_map(dados) <- consultar_json("#{@url_cidades}?#{consulta}") do
      case Map.get(dados, "results", []) do
        [%{"name" => nome, "latitude" => lat, "longitude" => lng} = local | _outros]
        when is_binary(nome) and is_number(lat) and is_number(lng) ->
          {:ok, local}

        [] ->
          {:error, :cidade_inexistente}

        _ ->
          {:error, :resposta_invalida}
      end
    end
  end

  defp extrair_horario(nil), do: {:ok, "não ocorre hoje"}

  defp extrair_horario(<<_data::binary-size(10), "T", horario::binary-size(5), _resto::binary>>),
    do: {:ok, horario}

  defp extrair_horario(_valor), do: {:error, :horario_invalido}

  defp data_br(data), do: Calendar.strftime(data, "%d/%m/%Y")

  defp consultar_json(url) do
    requisitar = Application.get_env(:meu_bot, :requisitar_http, &HTTPoison.get/3)

    case requisitar.(url, @cabecalhos_http, @opcoes_http) do
      {:ok, %HTTPoison.Response{status_code: 200, body: corpo}} -> Jason.decode(corpo)
      {:ok, %HTTPoison.Response{status_code: codigo}} -> {:error, {:http, codigo}}
      {:error, _motivo} -> {:error, :falha_de_conexao}
    end
  end
end
