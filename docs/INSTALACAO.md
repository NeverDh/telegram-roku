# Instalação passo a passo

Este guia leva do zero até assistir vídeos do Telegram na TV. Leva uns 20 minutos na primeira vez.

O MTProto TV é um aplicativo **não oficial**, sem ligação com o Telegram. Como ele não está na loja da Roku, cada
pessoa instala a própria cópia no modo desenvolvedor do aparelho, com credenciais de API próprias.

## Do que você precisa

- Um **Roku** (stick, TV Roku ou Ultra) ligado à internet.
- Um **computador** na mesma rede Wi-Fi do Roku, para gerar o pacote e enviá-lo pelo navegador.
  Linux e macOS funcionam direto. No Windows, use o WSL ou gere o zip à mão (passo 5).
- Uma **conta do Telegram** e o Telegram no celular, para entrar pelo QR code.

> **Contas com senha em duas etapas (verificação em duas etapas) ainda não conseguem entrar.** Se a sua tiver,
> desative temporariamente em *Telegram > Configurações > Privacidade e Segurança > Verificação em duas etapas*.

## 1. Ativar o modo desenvolvedor do Roku

1. Na tela inicial do Roku, aperte no controle, em sequência:
   **Home 3x, Cima 2x, Direita, Esquerda, Direita, Esquerda, Direita**.
2. Aparece a tela **Developer Settings**, com o endereço IP do Roku (ex.: `http://192.168.0.50`).
   **Anote esse IP.**
3. Escolha **Enable installer and restart**.
4. Aceite o acordo de licença do SDK (*I Agree*).
5. Crie uma **senha** para o modo desenvolvedor e anote. O usuário é sempre `rokudev`.
6. O Roku reinicia. Pronto: o modo desenvolvedor fica ativo até você desativá-lo.

Se perder o IP: *Configurações > Rede > Sobre*, no Roku.

## 2. Criar as suas credenciais da API do Telegram

O Telegram exige que cada aplicativo tenha um `api_id` e um `api_hash`. Eles identificam o **aplicativo**, não a
sua conta. Mesmo assim, são pessoais: **não publique e não compartilhe o seu `api_hash`.**

1. No computador, abra **https://my.telegram.org** e entre com o seu número de telefone. O código chega no app do
   Telegram, não por SMS.
2. Clique em **API development tools**.
3. Preencha o formulário:
   - **App title:** `MTProto TV` (ou o nome que quiser)
   - **Short name:** `mtprototv` (5 a 32 letras e números)
   - **Platform:** *Other*
   - **URL** e **Description:** opcionais
4. Clique em **Create application**.
5. Copie o **App api_id** (um número) e o **App api_hash** (32 letras e números).

## 3. Baixar o código

```bash
git clone https://github.com/NeverDh/telegram-roku.git
cd telegram-roku
```

Sem git: no GitHub, *Code > Download ZIP*, e descompacte.

## 4. Colocar as credenciais

```bash
cp examples/config.example.brs roku/source/lib/config.brs
```

Abra `roku/source/lib/config.brs` num editor de texto e troque o `0` e o `""` pelos seus valores:

```brightscript
function mtApiId() as integer
    return 1234567              ' seu App api_id
end function

function mtApiHash() as string
    return "0123456789abcdef0123456789abcdef"   ' seu App api_hash
end function
```

Esse arquivo está no `.gitignore` e nunca vai para o GitHub.

## 5. Gerar o pacote

```bash
./deploy.sh
```

Isso cria `dist/mtproto-tv.zip`. O zip contém o seu `api_hash`: **não compartilhe o zip.**

**No Windows, sem WSL:** dentro da pasta `roku`, selecione `manifest`, `source`, `components`, `images` e `schema`,
clique com o botão direito e escolha *Enviar para > Pasta compactada*. O `manifest` precisa ficar na raiz do zip, e
não dentro de uma pasta `roku`.

## 6. Instalar no Roku

**Pelo navegador (qualquer sistema):**

1. No computador, abra `http://IP_DO_ROKU` (o IP do passo 1).
2. Entre com o usuário `rokudev` e a senha do passo 1.
3. Em **Development Application Installer**, clique em *Upload*, escolha `dist/mtproto-tv.zip` e clique em **Install**
   (ou *Replace*, se já houver um app instalado).
4. O app abre sozinho na TV e fica na tela inicial do Roku, no fim da lista de canais.

**Pela linha de comando (Linux, macOS, WSL):**

```bash
ROKU_IP=192.168.0.50 ./deploy.sh
```

A senha é pedida no terminal.

## 7. Entrar com o QR code

1. Na primeira vez, o app mostra **"Preparando conexão segura"**. Ele está criando a chave de criptografia com o
   Telegram, o que leva **cerca de 1 minuto** no Roku e só acontece uma vez.
2. Aparece um QR code. No celular: **Telegram > Configurações > Dispositivos > Conectar dispositivo** e aponte para a
   TV.
3. Se a sua conta estiver em outro servidor do Telegram, o app muda de servidor sozinho. Pode aparecer de novo
   "Preparando conexão segura" e, em seguida, um QR novo: escaneie de novo.
4. Pronto: aparecem as suas conversas. Da próxima vez, o app já abre logado.

Para sair da conta: botão **\*** > *Sair da conta*.

## Controles

| Onde | Tecla | O que faz |
|---|---|---|
| Listas | Cima / Baixo | move |
| Listas | **« »** | pula 10; duas vezes rápido, 100 |
| Listas | Esquerda / Direita | troca entre conversas e mensagens |
| Listas | **OK** | abre a conversa / toca o vídeo, a foto ou o áudio |
| Listas | **Play** | pesquisar (na lista: pelo nome; na conversa: nas mensagens) |
| Listas | **\*** | menu (pesquisar, log técnico, diagnóstico, sair da conta) |
| Listas | **Voltar** | volta para a lista; na lista, pergunta se quer sair do app |
| Vídeo | OK | mostra/esconde o painel técnico (velocidade de download) |
| Foto | Esquerda / Direita | foto anterior / próxima |
| Áudio | OK, « » | pausar/continuar, voltar/avançar 15 s |
| Qualquer tela | **Replay** (↺) | mostra/esconde o log técnico |

## Problemas comuns

| Sintoma | O que fazer |
|---|---|
| O app abre e fecha na hora | O `config.brs` provavelmente tem erro de digitação. Confira aspas e números e gere o zip de novo. |
| "CONNECTION_API_ID_INVALID" no log | `api_id` ou `api_hash` errados ou vazios (passo 4). |
| O celular diz "token expirado" ao escanear | Aperte **OK** na TV para gerar um QR novo e escaneie logo. |
| "Preparando conexão segura" demora | Normal na primeira vez e a cada servidor novo do Telegram (~1 min). |
| Vídeo para para carregar | A velocidade depende da rede e do modelo do Roku. O app escolhe a menor versão do vídeo quando o Telegram oferece. |
| Quer ver o que está acontecendo | Botão Replay (log na tela) ou, no computador, `telnet IP_DO_ROKU 8085`. |

## Atualizar, remover, desligar o modo desenvolvedor

- **Atualizar:** baixe o código novo (`git pull`), gere o zip e instale de novo (passo 6). O login continua salvo.
- **Remover o app:** em `http://IP_DO_ROKU`, clique em **Delete**.
- **Desativar o modo desenvolvedor:** repita a sequência do passo 1 e escolha *Disable installer and restart*. O app
  instalado é removido.

O Roku aceita **um** app de desenvolvedor por vez: instalar outro substitui este.
