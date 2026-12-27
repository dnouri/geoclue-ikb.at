import socket,selectors,time,os,glob
ports=[53099,9229,1747,17500]
sel=selectors.DefaultSelector(); socks=[]
log=open('canary-hits.log','a',buffering=1)
def pid_for_peer(peer_port):
    try:
        for fn in ('/proc/net/tcp','/proc/net/tcp6'):
            for l in open(fn).read().splitlines()[1:]:
                f=l.split(); local,rem,st,inode=f[1],f[2],f[3],f[9]
                try: rp=int(rem.split(':')[1],16)
                except: continue
                if rp==peer_port and inode!='0':
                    for pdir in glob.glob('/proc/[0-9]*'):
                        try:
                            for fd in os.listdir(pdir+'/fd'):
                                try:
                                    if os.readlink(pdir+'/fd/'+fd)==f'socket:[{inode}]':
                                        pid=pdir.split('/')[-1]
                                        comm=open(f'{pdir}/comm').read().strip()
                                        cmd=open(f'{pdir}/cmdline','rb').read().replace(b'\0',b' ').decode('utf-8','replace').strip()
                                        return f"{pid}:{comm}:{cmd[:120]}"
                                except OSError: pass
                        except OSError: pass
    except Exception as e: return f'ERR:{e}'
    return 'unknown'
for p in ports:
    s=socket.socket(socket.AF_INET,socket.SOCK_STREAM); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
    try:
        s.bind(('127.0.0.1',p)); s.listen(16); s.setblocking(False); sel.register(s,selectors.EVENT_READ,('listen',p)); socks.append(s)
        log.write(f"{time.strftime('%H:%M:%S')} LISTEN 127.0.0.1:{p}\n")
    except OSError as e:
        log.write(f"{time.strftime('%H:%M:%S')} BIND_FAIL {p} {e}\n")
def respond(p,data):
    if p in (9229,1747,17500,9222):
        return b'HTTP/1.0 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 8\r\n\r\ntrap-ok\n'
    return b'trap-ok\n'
end=time.time()+65
conns={}
while time.time()<end:
    for key,ev in sel.select(timeout=0.25):
        if key.data[0]=='listen':
            try: c,a=key.fileobj.accept(); c.setblocking(False); conns[c]=(time.time(),key.data[1],a,bytearray()); sel.register(c,selectors.EVENT_READ,('conn',key.data[1]))
            except OSError: pass
        else:
            c=key.fileobj; port=key.data[1]; ts,p,a,buf=conns[c]
            try:
                d=c.recv(512)
                if d:
                    buf.extend(d)
                    if len(buf)>=4 or not (d.startswith(b'GET') or d.startswith(b'POST')):
                        pass
                    # respond after first chunk to HTTP clients quickly
                    if len(buf)>0:
                        client=pid_for_peer(a[1])
                        preview=bytes(buf[:200]).decode('utf-8','replace').replace('\n','\\n').replace('\r','')
                        log.write(f"{time.strftime('%H:%M:%S')} CONN port={port} peer={a[0]}:{a[1]} client={client} bytes={len(buf)} data={preview!r}\n")
                        try: c.sendall(respond(port,bytes(buf)))
                        except OSError: pass
                        sel.unregister(c); conns.pop(c,None); c.close()
                else:
                    client=pid_for_peer(a[1])
                    log.write(f"{time.strftime('%H:%M:%S')} CONN_CLOSED port={port} peer={a[0]}:{a[1]} client={client} bytes={len(buf)}\n")
                    sel.unregister(c); conns.pop(c,None); c.close()
            except OSError as e:
                log.write(f"{time.strftime('%H:%M:%S')} ERR port={port} {e}\n"); sel.unregister(c); conns.pop(c,None); c.close()
for c in list(conns):
    try: sel.unregister(c); c.close()
    except: pass
for s in socks: s.close()
log.write(f"{time.strftime('%H:%M:%S')} SERVER_STOP\n")
