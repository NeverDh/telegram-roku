' ============================================================
' parsrc.brs - fonte de blocos para o proxy usando N FileWorkerTask em paralelo.
' getPart(offset): agenda o bloco pedido + leitura antecipada nos workers livres e espera o pedido ficar pronto.
' Os workers gravam o bloco em tmp:/vp_<offset>.bin; aqui ele é lido e apagado.
' ============================================================

' nBase workers normalmente (deixa núcleo livre para o player); até nMax quando o player está esperando dados.
function parSourceNew(video as object, nBase as integer, nMax as integer) as object
    nWorkers = nMax
    psz& = filePartSize() + 0&
    src = {
        total: tlLongVal(video.size), mime: video.mime, partSize: psz&,
        port: CreateObject("roMessagePort"),
        workers: [], busy: [], inflight: {}, ready: {}, failed: {},
        ahead: parAhead(video, nBase),    ' quantos blocos à frente manter pedidos/prontos (~10 s de vídeo)
        startT: CreateObject("roTimespan"), bytes: 0&,
        getPart: parGetPart, schedule: parSchedule, handle: parHandle, duplicate: parDuplicate
    }
    ' +1 worker de reserva: só pega bloco atrasado (socorro); normalmente fica parado, sem gastar CPU
    ' Vídeo pesado (> 300 KB/s) já começa com +1 worker.
    if video.need <> invalid and video.need > 300 and nBase < nMax then nBase = nBase + 1
    src.base = nBase
    src.maxW = nMax
    src.active = nBase
    src.fastStreak = 0
    for i = 0 to nWorkers
        w = CreateObject("roSGNode", "FileWorkerTask")
        w.id = "w" + i.ToStr()
        w.video = video
        w.observeField("done", src.port)
        w.observeField("failed", src.port)
        w.control = "RUN"
        src.workers.Push(w)
        src.busy.Push({})           ' blocos em andamento nesse worker (até wkCap)
    end for
    mtLog(src.base.ToStr() + " workers (até " + nMax.ToStr() + " sob demanda) + 1 de reserva, " + src.ahead.ToStr() + " blocos à frente")
    return src
end function

' Blocos à frente para ter ~10 s de vídeo de folga (pela taxa tamanho/duração do vídeo), entre 2x workers e 24
function parAhead(video as object, nWorkers as integer) as integer
    a = nWorkers * 2
    if video.need <> invalid and video.need > 0 then
        b = Int(video.need * 10 * 1024 / filePartSize()) + 1
        if b > a then a = b
    end if
    if a > 24 then a = 24
    return a
end function

sub parStop(src as object)
    for each w in src.workers
        w.stop = true
    end for
end sub

' Agenda blocos a partir de offset para os workers livres; descarta prontos fora da janela
sub parSchedule(offset as LongInteger)
    psz& = m.partSize
    ' guarda até 32 blocos prontos; se passar, descarta os mais distantes da posição atual
    ' (o player pula para o fim do MP4 e volta: não jogar fora o começo já baixado)
    keys = m.ready.Keys()
    while keys.Count() > 32
        far = "" : farD& = -1
        for each k in keys
            d& = parseLong(k) - offset
            if d& < 0 then d& = -d& + 1000000000000&
            if d& > farD& then farD& = d& : far = k
        end for
        m.ready.Delete(far)
        keys = m.ready.Keys()
    end while
    for j = 0 to m.ahead - 1
        off& = offset + j * psz&
        if off& < m.total then
            key = off&.ToStr()
            if m.ready[key] = invalid and m.inflight[key] = invalid then
                idx = parPickWorker(m.busy, 0, m.active - 1)
                if idx < 0 then return
                m.busy[idx][key] = true
                m.inflight[key] = 1            ' nº de workers trabalhando nesse bloco
                m.workers[idx].job = key
            end if
        end if
    end for
end sub

' Pipelining: cada worker aceita até 2 blocos (um decifrando, outro viajando na rede)
function parWkCap() as integer
    return 2
end function

' Worker com menos carga (< cap) no intervalo [i0, i1]; -1 se todos cheios
function parPickWorker(busy as object, i0 as integer, i1 as integer) as integer
    best = -1
    bestN = parWkCap()
    if i1 >= i0 then
        for i = i0 to i1
            n = busy[i].Count()
            if n < bestN then best = i : bestN = n
        end for
    else
        for i = i0 to i1 step -1
            n = busy[i].Count()
            if n < bestN then best = i : bestN = n
        end for
    end if
    return best
end function

' Trata um evento de worker: done = "offset|ms|decifrarMs", failed = "offset|erro".
' Pode haver 2 workers no mesmo bloco (socorro): vale o primeiro que terminar.
sub parHandle(ev as object)
    if type(ev) <> "roSGNodeEvent" then return
    idx = Val(Mid(ev.getNode(), 2))
    parts = ev.getData().Split("|")
    key = parts[0]
    if m.busy[idx][key] = invalid then return
    m.busy[idx].Delete(key)
    nLeft = 0
    if m.inflight[key] <> invalid then nLeft = m.inflight[key] - 1
    if nLeft > 0 then m.inflight[key] = nLeft else m.inflight.Delete(key)
    path = "tmp:/vp_w" + idx.ToStr() + "_" + key + ".bin"
    if ev.getField() = "done" then
        if m.ready[key] = invalid then
            ba = CreateObject("roByteArray")
            ba.ReadFile(path)
            m.ready[key] = ba
            m.bytes = m.bytes + ba.Count()
            secs = m.startT.TotalMilliseconds() / 1000
            rate = 0
            if secs > 0 then rate = Int(m.bytes / 1024 / secs)
            mtLog("bloco " + (parseLong(key) \ m.partSize).ToStr() + " (w" + idx.ToStr() + "): " + parts[1] + " ms, decifrar " + parts[2] + " ms | vazão total " + rate.ToStr() + " KB/s")
        end if
        DeleteFile(path)
    else
        mtLog("bloco " + (parseLong(key) \ m.partSize).ToStr() + " falhou no w" + idx.ToStr() + ": " + parts[1])
        if nLeft = 0 and m.ready[key] = invalid then m.failed[key] = parts[1]
    end if
end sub

' Manda um bloco já em andamento também para outro worker (o primeiro está demorando demais).
' Prefere a reserva (último) e workers vazios.
function parDuplicate(key as string) as boolean
    last = m.busy.Count() - 1
    i = -1
    if m.busy[last].Count() = 0 then i = last
    if i < 0 then i = parPickWorker(m.busy, last, 0)
    if i < 0 then return false
    if m.busy[i][key] <> invalid then return false
    m.busy[i][key] = true
    if m.inflight[key] = invalid then m.inflight[key] = 1 else m.inflight[key] = m.inflight[key] + 1
    m.workers[i].job = key
    mtLog("bloco " + (parseLong(key) \ m.partSize).ToStr() + " atrasado: pedido também ao w" + i.ToStr())
    return true
end function

function parGetPart(offset as LongInteger) as dynamic
    key = offset.ToStr()
    m.schedule(offset)
    t = CreateObject("roTimespan")
    dupT = CreateObject("roTimespan")
    while true
        r = m.ready[key]
        if r <> invalid then
            m.ready.Delete(key)
            ' player parou de esperar (8 blocos seguidos entregues na hora): volta ao número base de workers.
            ' (Não dá para medir pela fila de prontos: o player do Roku consome tudo que chega para o buffer dele.)
            if t.TotalMilliseconds() < 100 then m.fastStreak = m.fastStreak + 1 else m.fastStreak = 0
            if m.active > m.base and m.fastStreak >= 8 then
                m.active = m.base
                mtLog("player com folga: " + m.active.ToStr() + " workers")
            end if
            m.schedule(offset + m.partSize)   ' mantém os workers ocupados com o que vem depois
            return r
        end if
        if m.failed[key] <> invalid then
            m.lastErr = m.failed[key]
            m.failed.Delete(key)
            return invalid
        end if
        ' player esperando há > 1 s: liga os workers extras até o buffer se recompor
        if m.active < m.maxW and t.TotalMilliseconds() > 1000 then
            m.active = m.maxW
            mtLog("player esperando: " + m.active.ToStr() + " workers")
            m.schedule(offset)
        end if
        ' bloco que o player espera passou de 2,5 s: duplica o pedido (vale o primeiro que chegar).
        ' Com 128 KB o normal é ~0,9 s; 2,5 s já é tropeço de rede (antes 8 s virava parada visível de 5 s).
        if dupT.TotalMilliseconds() > 2500 and m.inflight[key] <> invalid then
            if m.duplicate(key) then dupT.Mark()
        end if
        if t.TotalMilliseconds() > 45000 then mtLog("timeout esperando bloco " + key) : return invalid
        if proxyStopRequested() then return invalid      ' usuário saiu do vídeo: não segura a porta esperando bloco
        ev = wait(500, m.port)
        if ev <> invalid then
            m.handle(ev)
            m.schedule(offset)
        end if
    end while
    return invalid
end function
