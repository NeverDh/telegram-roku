' Copie este arquivo para roku/source/lib/config.brs e preencha com as SUAS credenciais da API do Telegram:
' https://my.telegram.org -> API development tools.
' O config.brs real está no .gitignore: nunca publique o seu api_hash.
' Com api_id 0 o servidor responde CONNECTION_API_ID_INVALID (útil só para testar a criptografia).
function mtApiId() as integer
    return 0
end function

function mtApiHash() as string
    return ""
end function
