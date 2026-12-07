# RotaLeve

RotaLeve é um bot de viagem para Discord feito com Elixir. Ele consulta a hora UTC, o câmbio em reais, os feriados de um país e os horários do sol. Por mensagem direta, cada pessoa pode guardar seu próximo destino.

## Tecnologias e pré-requisitos

- Elixir 1.20 com Erlang/OTP 28. O Mix acompanha o Elixir.
- Nostrum para receber e responder a mensagens do Discord.
- HTTPoison para fazer requisições REST e Jason para trabalhar com JSON.
- Git, uma aplicação de bot no Discord e um servidor de teste em que você possa instalá-la.

## Instalação

```sh
git clone https://github.com/Diegofreitas-mend/RotaLeve.git
cd RotaLeve
mix local.hex --force
mix local.rebar --force
mix deps.get
```

No [Discord Developer Portal](https://discord.com/developers/applications), crie uma aplicação. Na página **Bot**, habilite **Message Content Intent** e obtenha o token. Na página **Installation**, use **Guild Install** com o escopo `bot` e conceda **View Channels** e **Send Messages** nos canais de teste. Abra o link de instalação e selecione o servidor. [Instruções do Discord](https://docs.discord.com/developers/quick-start/getting-started)

## Execução

Defina `DISCORD_TOKEN` na mesma sessão de terminal em que vai iniciar o bot. O arquivo `config/runtime.exs` lê essa variável ao iniciar a aplicação. Guarde o token em local privado e use a entrada protegida abaixo.

**PowerShell**

```powershell
$segredo = Read-Host 'Token do Discord' -AsSecureString
$env:DISCORD_TOKEN = [System.Net.NetworkCredential]::new('', $segredo).Password
Remove-Variable segredo
mix run --no-halt
```

**Bash**

```bash
read -rsp 'Token do Discord: ' DISCORD_TOKEN
printf '\n'
export DISCORD_TOKEN
mix run --no-halt
```

Com o bot on-line, envie `!hora` no canal de teste. Para guardar um destino, abra uma mensagem direta com o bot. Encerre o processo com `Ctrl+C`.

## Comandos

| Comando | Entrada de exemplo | Resposta de exemplo |
| --- | --- | --- |
| `!hora` | `!hora` | Hora UTC agora: 14:32. |
| `!cambio <moeda>` | `!cambio USD` | 1 USD = R$ 5,20 · Taxa de referência de 04/12/2026. |
| `!feriados <país> <ano>` | `!feriados AT 2026` | `01/01 · New Year's Day` e `06/01 · Epiphany`. |
| `!sol <cidade>` | `!sol Fortaleza, Ceará` | Fortaleza, Ceará, Brasil · Nascer do sol às 05:14 · Pôr do sol às 17:29, no horário local. |
| `!destino salvar <cidade>` ou `!destino ver` | `!destino salvar São Luís`, seguido de `!destino ver` por mensagem direta | Destino salvo: São Luís. Depois, Seu destino é São Luís. |

Use `!help` para consultar a lista de comandos no próprio Discord.

Os horários e a cotação na tabela são ilustrativos. Use códigos como `USD` para moedas e `AT` ou `BR` para países. `!feriados` mostra os dois primeiros feriados públicos nacionais do ano, com os nomes devolvidos pela API. `!sol` usa o primeiro resultado da busca de cidades. Acrescente o estado ou país depois de uma vírgula para refinar a busca.

## APIs

| API | Dados consultados |
| --- | --- |
| [UTC Time](https://utctime.app/api) | Hora atual em UTC. |
| [Frankfurter v2](https://frankfurter.dev/) | Taxa de referência para uma unidade de moeda estrangeira em BRL. |
| [Nager.Date v4](https://nagerholidays.com/pt/api) | Feriados do país no ano solicitado. |
| [Open-Meteo Geocoding](https://open-meteo.com/en/docs/geocoding-api) | Coordenadas da cidade com dados de localização do GeoNames. |
| [Sunrise-Sunset.org v2](https://sunrise-sunset.org/api) | Horários locais de nascer e pôr do sol para as coordenadas recebidas da Open-Meteo. |

## Arquitetura

- `MeuBot.Application` inicia o supervisor OTP com o consumidor do Discord e o processo de persistência. Cada processo filho pode ser reiniciado individualmente.
- `MeuBot.Consumer` recebe o evento `MESSAGE_CREATE` e usa pattern matching em cláusulas de função para reconhecer os comandos.
- `MeuBot.Commands` valida os argumentos, consulta as APIs e prepara as respostas. O comando de feriados usa `Enum` e `|>` para selecionar, ordenar e limitar os resultados.
- `MeuBot.Store` mantém um mapa com o ID do autor e seu destino em um `GenServer`. `Map.put/3` devolve um novo mapa. O estado passa a usar o novo mapa após o JSON ser gravado com sucesso.

O arquivo `dados/destinos.json` é criado na primeira gravação. Cada conta pode ler e substituir o próprio destino. Quando o bot reinicia, o `Store` carrega os dados salvos. Guarde uma cópia desse arquivo se for mudar de pasta ou reinstalar o projeto. O Git ignora o diretório `dados/` e os arquivos `.env`.

## Testes

```sh
mix format --check-formatted
mix test
```

Os testes simulam as respostas HTTP e usam arquivos temporários para conferir o despacho dos comandos, falhas de APIs e a persistência após reiniciar o processo. Eles executam sem subir a conexão do Discord.

## Registro de uso de IA

O ChatGPT foi usado no planejamento, na pesquisa das APIs, na geração do código, na escrita dos testes e na documentação. As contribuições também constam no histórico de commits.
