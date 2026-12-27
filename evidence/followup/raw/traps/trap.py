import os,time,sys,ctypes,ctypes.util,struct,json,select
CAN=os.path.abspath(sys.argv[1]); OUT=sys.argv[2]; DUR=float(sys.argv[3])
# inotify via ctypes
libc=ctypes.CDLL(ctypes.util.find_library('c'), use_errno=True)
IN_ACCESS=0x1; IN_MODIFY=0x2; IN_ATTRIB=0x4; IN_CLOSE_WRITE=0x8; IN_CLOSE_NOWRITE=0x10; IN_OPEN=0x20
IN_CREATE=0x100; IN_DELETE=0x200; IN_DELETE_SELF=0x400; IN_MOVE_SELF=0x800; IN_MOVED_FROM=0x40; IN_MOVED_TO=0x80
fd=libc.inotify_init1(0x800|0x80000)  # IN_NONBLOCK|IN_CLOEXEC
if fd<0: raise OSError(ctypes.get_errno(),'inotify_init1')
wd=libc.inotify_add_watch(fd, CAN.encode(), IN_ACCESS|IN_MODIFY|IN_ATTRIB|IN_CLOSE_WRITE|IN_CLOSE_NOWRITE|IN_OPEN|IN_CREATE|IN_DELETE|IN_MOVED_FROM|IN_MOVED_TO)
if wd<0: raise OSError(ctypes.get_errno(),'inotify_add_watch')
flags=['OPEN','ACCESS','MODIFY','ATTRIB','CLOSE_WRITE','CLOSE_NOWRITE','MOVED_FROM','MOVED_TO','CREATE','DELETE']
def names(mask):
    vals={0x20:'OPEN',0x1:'ACCESS',0x2:'MODIFY',0x4:'ATTRIB',0x8:'CLOSE_WRITE',0x10:'CLOSE_NOWRITE',0x40:'MOVED_FROM',0x80:'MOVED_TO',0x100:'CREATE',0x200:'DELETE'}
    return '|'.join(v for k,v in vals.items() if mask&k)
def proc_info(pid):
    try:
        st=open(f'/proc/{pid}/stat').read(); i=st.rfind(')'); parts=st[i+2:].split()
        ppid=parts[1]; state=parts[0]; start=parts[19]
        comm=st[st.find('(')+1:i]
        try: cmd=open(f'/proc/{pid}/cmdline','rb').read().replace(b'\0',b' ').decode('utf-8','replace').strip()
        except: cmd=''
        return ppid,comm,cmd,start,state
    except: return None
t0=time.time(); end=t0+DUR
def scan():
    d={}
    for e in os.listdir('/proc'):
        if e.isdigit():
            x=proc_info(e)
            if x: d[e]=x
    return d
base=scan(); base_pids=set(base)
first_seen={}; last_seen={}; exits=[]
seen_events=[]
log=open(OUT,'w')
log.write(f"START {time.strftime('%H:%M:%S')} duration={DUR} baseline_pids={len(base)} canary={CAN}\n")
log.write(f"BASELINE_EXTRA_RELEVANT:\n")
for p,x in sorted(base.items(), key=lambda kv:int(kv[0])):
    ppid,comm,cmd,start,state=x
    if any(k in (comm+' '+cmd).lower() for k in ['geoclue','voxtype','pipewire','wireplumber','kded','keyd','ydotool','dropbox','splashtop','tor','ssh','node','python','speech','electron','brave','chrom']):
        log.write(f"  {p} ppid={ppid} comm={comm} cmd={cmd[:160]}\n")
log.flush()
known_fds=set()
while time.time()<end:
    ts=time.strftime('%H:%M:%S')
    # inotify events
    r,_,_=select.select([fd],[],[],0)
    if r:
        try:
            buf=os.read(fd,65536)
            off=0
            while off<len(buf):
                wd,ev,cookie,ln=struct.unpack_from('iIII',buf,off); off+=16
                name=buf[off:off+ln].rstrip(b'\0').decode('utf-8','replace'); off+=ln
                log.write(f"INOTIFY {ts} {names(ev)} file={name}\n"); log.flush()
        except BlockingIOError: pass
    cur=scan(); curp=set(cur)
    for p in curp-base_pids:
        if p not in first_seen:
            first_seen[p]=time.time()
            ppid,comm,cmd,start,state=cur[p]
            log.write(f"NEW_PID {ts} pid={p} ppid={ppid} comm={comm} start={start} state={state} cmd={cmd[:300]}\n"); log.flush()
    for p in list(last_seen):
        if p not in curp:
            ppid,comm,cmd,start,state=last_seen[p]
            log.write(f"EXIT_PID {ts} pid={p} comm={comm} lifetime={time.time()-first_seen.get(p,time.time()):.1f}s cmd={cmd[:200]}\n")
            del last_seen[p]
    last_seen.update(cur)
    # open fds referencing canary
    hits=set()
    for p in curp:
        try:
            for fdn in os.listdir(f'/proc/{p}/fd'):
                try:
                    t=os.readlink(f'/proc/{p}/fd/{fdn}')
                    if CAN in t: hits.add((p,cur[p][1],cur[p][2][:120],t))
                except OSError: pass
        except OSError: pass
    for h in hits-known_fds:
        log.write(f"FD_HIT {ts} pid={h[0]} comm={h[1]} cmd={h[2]} target={h[3]}\n"); log.flush()
    known_fds |= hits
    time.sleep(0.25)
log.write(f"END {time.strftime('%H:%M:%S')}\n")
log.close(); os.close(fd)
