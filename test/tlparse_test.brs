' Testa o parser TL genérico com respostas reais que não exigem login
sub main()
    s = mtOpen(2)
    if s = invalid then print "sem conexão" : return
    tests = [
        { name: "help.getConfig", q: tlCtor("c4f9186b") },
        { name: "help.getCountriesList", q: baConcat([tlCtor("735787a8"), tlString("pt"), tlInt(0)]) }
    ]
    for each tc in tests
        r = mtInvoke(s, tc.q)
        e = mtRpcError(r)
        if e <> invalid then
            print tc.name; " ERRO "; e.message
        else
            t = CreateObject("roTimespan")
            obj = tlParse(r)
            ms = t.TotalMilliseconds()
            if obj = invalid then
                print tc.name; " FALHOU: "; r.fail
            else
                print tc.name; " -> "; obj["_"]; " consumiu "; r.ofs; "/"; r.buf.Count(); " bytes em "; ms; " ms"
                if obj["_"] = "config" then print "   dc_options="; obj.dc_options.Count(); " this_dc="; obj.this_dc; " primeiro="; obj.dc_options[0].ip_address
                if obj["_"] = "help.countriesList" then
                    print "   países="; obj.countries.Count()
                    for each c in obj.countries
                        if c.iso2 = "BR" then print "   BR -> "; c.default_name; " / "; c.name; " +"; c.country_codes[0].country_code
                    end for
                end if
            end if
        end if
    end for
    tcpClose(s.conn)
end sub
