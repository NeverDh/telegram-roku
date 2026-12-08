sub main()
    tests = ["HELLO", "tg://login?token=AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyA", "tg://login?token=" + String(120, "x")]
    for each s in tests
        for msk = -1 to 7
            t = CreateObject("roTimespan")
            r = qrEncode(s, msk)
            print "QR|"; msk; "|"; r.version; "|"; r.mask; "|"; t.TotalMilliseconds(); "|"; r.rows.Join(",")
        end for
    end for
end sub
