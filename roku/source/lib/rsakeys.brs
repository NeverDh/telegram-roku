' Chaves públicas RSA do Telegram (produção).
' Fonte: telegramdesktop/tdesktop, mtproto_dc_options.cpp
' fp = fingerprint como aparece no fio (8 bytes LE, hex)
function mtRsaKeys() as object
    return [
        {
            fp: "85fd64de851d9dd0",
            e: "010001",
            n: "e8bb3305c0b52c6cf2afdf7637313489e63e05268e5badb601af417786472e5f93b85438968e20e6729a301c0afc121bf7151f834436f7fda680847a66bf64accec78ee21c0b316f0edafe2f41908da7bd1f4a5107638eeb67040ace472a14f90d9f7c2b7def99688ba3073adb5750bb02964902a359fe745d8170e36876d4fd8a5d41b2a76cbff9a13267eb9580b2d06d10357448d20d9da2191cb5d8c93982961cdfdeda629e37f1fb09a0722027696032fe61ed663db7a37f6f263d370f69db53a0dc0a1748bdaaff6209d5645485e6e001d1953255757e4b8e42813347b11da6ab500fd0ace7e6dfa3736199ccaf9397ed0745a427dcfa6cd67bcb1acff3"
        }
    ]
end function
