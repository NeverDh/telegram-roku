' Benchmark: decifra kb KB com aesIgeDecryptFast (mede se várias Tasks rodam em paralelo)
sub init()
    m.top.functionName = "runBench"
end sub

sub runBench()
    k = randomBytes(32) : iv = randomBytes(32)
    data = randomBytes(1024)
    while data.Count() < m.top.kb * 1024
        data.Append(data)
    end while
    data = baSlice(data, 0, m.top.kb * 1024)
    t = CreateObject("roTimespan")
    aesIgeDecryptFast(data, k, iv)
    ms = t.TotalMilliseconds()
    mtLog("bench " + m.top.label + ": " + m.top.kb.ToStr() + " KB em " + ms.ToStr() + " ms = " + Int(m.top.kb * 1000 / ms).ToStr() + " KB/s")
    m.top.ms = ms
end sub
