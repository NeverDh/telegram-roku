# MTProto TV

Cliente do Telegram para Roku escrito **100% em BrightScript**, rodando direto na TV, **sem servidor intermediário**.
O protocolo do Telegram (**MTProto 2.0**) foi implementado do zero dentro do app: números grandes, RSA,
Diffie-Hellman, AES-256-IGE, serialização TL, gzip e um parser TL genérico guiado pelo schema oficial (layer 237).

> Projeto **não oficial**, sem ligação com o Telegram. Usa a API pública do Telegram com credenciais de quem instala.

**Para instalar no seu Roku: [`docs/INSTALACAO.md`](docs/INSTALACAO.md)** (modo desenvolvedor, credenciais do
Telegram, gerar e enviar o pacote, login pelo QR code).

## O que funciona

- **Login por QR code**, escaneando com o Telegram do celular. Muda sozinho para o servidor da conta e fica logado.
- **Conversas** no visual do Telegram (tema escuro, avatares, não lidas). A lista se atualiza sozinha a cada 30 s e
  carrega mais conversas ao chegar no fim.
- **Mensagens** em balões, com mensagens mais antigas carregadas ao chegar no topo, barra de rolagem, posição
  ("37 de 100+") e saltos de 10 ou 100 com « ».
- **Pesquisa** (botão Play): por nome na lista de conversas, e no Telegram dentro de uma conversa.
- **Vídeos** em HD no player nativo do Roku, com avançar e voltar. Escolhe sozinho a melhor qualidade que a rede
  aguenta quando o Telegram oferece versões menores. Vídeos com som **AAC 5.1**, que o Roku stick não toca, saem em
  mono com o canal central (diálogos), convertidos na hora sem decodificar o áudio
  ([como](conhecimento/aac-51-para-mono.md)).
- **Fotos** em tela cheia, passando para a anterior e a próxima.
- **Áudios** de voz e músicas, com pausa e avanço de 15 s.

Ainda não: contas com verificação em duas etapas (2FA), enviar mensagens, miniaturas, figurinhas e GIFs.

## Como o vídeo toca sem servidor

O player do Roku só aceita uma URL HTTP, e o Telegram entrega arquivos em pedaços criptografados pelo MTProto.
O app sobe um **servidor HTTP dentro dele mesmo** (`127.0.0.1:8899`, com suporte a Range). Por trás dele, de 3 a 6
**workers** (Tasks em núcleos separados, cada um com a sua conexão MTProto) baixam e decifram pedaços de 128 KB em
paralelo, com pipelining, duplicação de pedaços atrasados e ~10 s de vídeo à frente. Detalhes em
[`memoria/player-video-arquitetura.md`](memoria/player-video-arquitetura.md).

O gargalo é decifrar AES-IGE em BrightScript, que não tem esse modo nativo. A cadeia foi montada sobre o AES-CBC do
Roku com 6 blocos por chamada: **42 µs por bloco de 16 bytes, ~371 KB/s por núcleo**. Explicação em
[`conhecimento/aes-ige-no-roku.md`](conhecimento/aes-ige-no-roku.md).

## Desempenho medido num Roku stick

| O quê | Resultado |
|---|---|
| Criar a chave com o Telegram (só na 1ª vez por servidor) | ~50–75 s |
| Abrir o app já logado | ~1 s até as conversas |
| Decifrar AES-IGE | ~371 KB/s por núcleo |
| Vazão de vídeo (6 workers) | até ~580 KB/s |
| Vídeo 1920x960 a ~237 KB/s | toca liso |
| Foto 588x330 | ~0,8 s |
| Converter áudio AAC 5.1 → mono | ~1,5 ms por quadro (~6% de um núcleo) |

## Para desenvolvedores

```bash
cp examples/config.example.brs roku/source/lib/config.brs   # seu api_id/api_hash
./deploy.sh                                                 # gera dist/mtproto-tv.zip
ROKU_IP=192.168.0.50 ./deploy.sh                            # gera e instala
./test/run-local.sh                                         # roda o MTProto no PC (brs-node, Node 20+)
```

- Validação estática: `bsc --rootDir roku --createPackage false` ([BrighterScript](https://github.com/rokucommunity/brighterscript)).
- Log do aparelho: `telnet IP_DO_ROKU 8085`. A árvore de nós da tela pode ser lida pela rede com
  `curl http://IP_DO_ROKU:8060/query/sgnodes/all`.
- **Nunca publique** `roku/source/lib/config.brs` nem o zip gerado: os dois contêm o seu `api_hash`.

### Estrutura

| Caminho | O que faz |
|---|---|
| `roku/source/lib/bigint.brs` | Inteiros grandes (limbs de 30 bits, Montgomery) |
| `roku/source/lib/crypto.brs` | SHA-1/256, AES-256-IGE (inclusive a versão rápida), aleatoriedade |
| `roku/source/lib/tl.brs`, `tlparse.brs` | Serialização TL e parser genérico guiado por `roku/schema/api.json` |
| `roku/source/lib/transport.brs`, `mtproto.brs` | TCP, handshake, criptografia de mensagens, RPC, sessões por DC |
| `roku/source/lib/auth.brs`, `qr.brs` | Login por QR code e gerador de QR |
| `roku/source/lib/chats.brs`, `history.brs` | Conversas, mensagens, pesquisa, fotos, áudios, vídeos |
| `roku/source/lib/files.brs`, `parsrc.brs`, `proxy.brs` | Download por DC, workers paralelos e servidor HTTP local |
| `roku/components/` | Telas (SceneGraph) e Tasks |
| `tools/` | `api.tl` do Telegram e o gerador do schema JSON |
| `test/` | Testes que rodam no PC contra os servidores reais |

### Documentação

- [`CHANGELOG.md`](CHANGELOG.md): o que mudou em cada versão.
- [`docs/HISTORIA.md`](docs/HISTORIA.md): os problemas encontrados e como foram resolvidos.
- [`conhecimento/brightscript-de-para.md`](conhecimento/brightscript-de-para.md): BrightScript para quem vem de
  outras linguagens, armadilhas do Roku e formatos de mídia testados.
- [`INDICE.md`](INDICE.md), [`memoria/`](memoria/): base de conhecimento do projeto (usada também por agentes de IA).

## Notas de segurança

- O expoente secreto do Diffie-Hellman tem 256 bits: cerca de 128 bits de segurança, o mesmo nível do grupo de
  2048 bits, e ~8x mais rápido.
- O Roku não tem gerador aleatório criptográfico exposto; `randomBytes` mistura UUIDs v4 do sistema, o relógio e
  `Rnd()` num pool SHA-256.
- O app confere o `dh_prime` contra o primo conhecido do Telegram, os intervalos de g_a/g_b, os hashes da troca DH e o
  `msg_key` de cada mensagem recebida.
- A chave de autorização fica no registro do app no Roku. Para apagar: *Sair da conta* no menu, ou remover o app.

## Licença

[MIT](LICENSE).
