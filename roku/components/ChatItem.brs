sub init()
    m.bg = m.top.findNode("bg")
    m.avatar = m.top.findNode("avatar")
    m.initials = m.top.findNode("initials")
    m.title = m.top.findNode("title")
    m.time = m.top.findNode("time")
    m.preview = m.top.findNode("preview")
    m.badge = m.top.findNode("badge")
    m.badgeTxt = m.top.findNode("badgeTxt")
    m.initials.font = uiFont(28, true)
    m.title.font = uiFont(28, true)
    m.time.font = uiFont(21, false)
    m.preview.font = uiFont(24, false)
    m.badgeTxt.font = uiFont(20, true)
end sub

function uiFont(size as integer, bold as boolean) as object
    f = CreateObject("roSGNode", "Font")
    if bold then f.uri = "font:BoldSystemFontFile" else f.uri = "font:SystemFontFile"
    f.size = size
    return f
end function

sub showContent()
    c = m.top.itemContent
    if c = invalid then return
    m.avatar.blendColor = c.color
    m.initials.text = c.initials
    m.title.text = c.title
    m.time.text = c.time
    m.preview.text = c.description
    if c.unread > 0 then
        n = c.unread.ToStr()
        if c.unread > 999 then n = "999+"
        w = 22 + Len(n) * 12
        if w < 34 then w = 34
        m.badge.width = w
        m.badge.translation = [612 - w, 62]
        m.badgeTxt.width = w
        m.badgeTxt.text = n
        m.badge.visible = true
        m.preview.width = 430 - w
    else
        m.badge.visible = false
        m.preview.width = 470
    end if
end sub

' Foco: fundo azul de seleção do Telegram (e o selo fica branco para contrastar)
sub showFocus()
    if m.top.focusPercent > 0.5 then
        m.bg.color = "0x2B5278FF"
        m.time.color = "0xC6D7E8FF"
        m.preview.color = "0xC6D7E8FF"
        m.badge.blendColor = "0xFFFFFFFF"
        m.badgeTxt.color = "0x2B5278FF"
    else
        m.bg.color = "0x17212BFF"
        m.time.color = "0x708499FF"
        m.preview.color = "0x708499FF"
        m.badge.blendColor = "0x5288C1FF"
        m.badgeTxt.color = "0xFFFFFFFF"
    end if
end sub
