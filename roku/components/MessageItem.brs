sub init()
    m.ring = m.top.findNode("ring")
    m.bubble = m.top.findNode("bubble")
    m.sender = m.top.findNode("sender")
    m.media = m.top.findNode("media")
    m.mediaBg = m.top.findNode("mediaBg")
    m.mediaTxt = m.top.findNode("mediaTxt")
    m.mediaCap = m.top.findNode("mediaCap")
    m.play = m.top.findNode("play")
    m.photoIcon = m.top.findNode("photoIcon")
    m.text = m.top.findNode("text")
    m.time = m.top.findNode("time")
    m.sender.font = uiFont(22, true)
    m.text.font = uiFont(26, false)
    m.time.font = uiFont(19, false)
    m.mediaTxt.font = uiFont(22, false)
    m.mediaCap.font = uiFont(24, true)
    m.metaFont = uiFont(20, false)
    m.metaFontBig = m.mediaTxt.font
end sub

function uiFont(size as integer, bold as boolean) as object
    f = CreateObject("roSGNode", "Font")
    if bold then f.uri = "font:BoldSystemFontFile" else f.uri = "font:SystemFontFile"
    f.size = size
    return f
end function

' Layout do balão (item de 1180 x 150)
sub showContent()
    c = m.top.itemContent
    if c = invalid then return
    W = 1180
    hasSender = (not c.out) and c.sender <> ""
    ' cartão de mídia (vídeo, foto ou áudio) com ícone e dados; demais mídias viram texto "[Figurinha] ..."
    hasCard = c.mediaKind <> invalid and c.mediaKind <> ""
    txt = c.text
    if (not hasCard) and c.mediaLabel <> "" then txt = (c.mediaLabel + " " + txt).Trim()
    ' largura: vídeo fixo; texto proporcional ao tamanho (2 linhas no máximo)
    if hasCard then
        bw = 760
    else
        bw = Len(txt) * 14 + 150
        if hasSender and bw < Len(c.sender) * 13 + 60 then bw = Len(c.sender) * 13 + 60
        if bw < 240 then bw = 240
        if bw > 900 then bw = 900
    end if
    bh = 140
    if c.out then x = W - bw else x = 0
    m.bubble.translation = [x, 0]
    m.bubble.width = bw
    m.bubble.height = bh
    m.ring.translation = [x - 4, -4]
    m.ring.width = bw + 8
    m.ring.height = bh + 8
    if c.out then m.bubble.blendColor = "0x2B5278FF" else m.bubble.blendColor = "0x182533FF"
    y = 12
    if hasSender then
        m.sender.text = c.sender
        m.sender.translation = [x + 22, y]
        m.sender.width = bw - 44
        m.sender.visible = true
        y = y + 32
    else
        m.sender.visible = false
    end if
    if hasCard then
        m.media.visible = true
        isPhoto = c.mediaKind = "photo"
        m.photoIcon.visible = isPhoto
        m.play.visible = not isPhoto
        m.media.translation = [x + 18, y]
        m.mediaBg.width = bw - 36
        m.mediaTxt.text = c.mediaLabel
        ' legenda do vídeo (ex.: nome do episódio no canal) dentro do cartão, acima dos dados técnicos
        if c.text <> "" then
            m.mediaCap.visible = true
            m.mediaCap.text = c.text
            m.mediaCap.width = bw - 36 - 96 - 12
            m.mediaTxt.font = m.metaFont
            m.mediaTxt.color = "0x9FB3C8FF"
            m.mediaTxt.vertAlign = "top"
            m.mediaTxt.translation = [84, 44]
            m.mediaTxt.height = 28
            m.mediaTxt.width = bw - 36 - 96 - 130
        else
            m.mediaCap.visible = false
            m.mediaTxt.font = m.metaFontBig
            m.mediaTxt.color = "0xF5F5F5FF"
            m.mediaTxt.vertAlign = "center"
            m.mediaTxt.translation = [84, 0]
            m.mediaTxt.height = 76
            m.mediaTxt.width = bw - 36 - 96
        end if
        y = y + 82
    else
        m.media.visible = false
        if hasSender then m.text.maxLines = 2 else m.text.maxLines = 3
    end if
    m.text.visible = not hasCard
    m.text.text = txt
    m.text.translation = [x + 22, y]
    m.text.width = bw - 44
    m.text.height = bh - y - 30
    m.time.text = c.time
    m.time.translation = [x + bw - 140, bh - 32]
    m.time.width = 120
end sub

sub showFocus()
    m.ring.visible = m.top.focusPercent > 0.5
end sub
