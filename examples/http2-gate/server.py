import socket, ssl, struct, sys, json, threading, os

tables=json.load(open(os.environ.get('H2GATE_TABLES','/tmp/hpack_tables.json')))
codes={int(k):tuple(v) for k,v in tables['codes'].items()}
static=[(n,v) for _,n,v in tables['static']]
# huffman decode tree
tree={}
for sym,(code,length) in codes.items():
    node=tree
    for i in range(length-1,-1,-1):
        bit=(code>>i)&1
        node=node.setdefault(bit,{})
    node['sym']=sym

def huff_decode(data):
    out=bytearray(); node=tree
    for byte in data:
        for i in range(7,-1,-1):
            node=node[(byte>>i)&1]
            if 'sym' in node:
                if node['sym']!=256: out.append(node['sym'])
                node=tree
    return bytes(out)

class HpackDec:
    def __init__(self):
        self.dyn=[]  # newest first
    def get(self,idx):
        if idx<=61: return static[idx-1]
        return self.dyn[idx-62]
    def integer(self,data,pos,prefix):
        maxv=(1<<prefix)-1; val=data[pos]&maxv; pos+=1
        if val<maxv: return val,pos
        shift=0
        while True:
            b=data[pos]; pos+=1
            val+=(b&127)<<shift; shift+=7
            if not b&128: break
        return val,pos
    def string(self,data,pos):
        huff=data[pos]&128
        length,pos=self.integer(data,pos,7)
        raw=data[pos:pos+length]; pos+=length
        if huff: raw=huff_decode(raw)
        return raw.decode('latin1'),pos
    def decode(self,data):
        fields=[]; pos=0
        while pos<len(data):
            b=data[pos]
            if b&128:
                idx,pos=self.integer(data,pos,7)
                fields.append(self.get(idx))
            elif b&64:
                idx,pos=self.integer(data,pos,6)
                if idx==0: name,pos=self.string(data,pos)
                else: name=self.get(idx)[0]
                value,pos=self.string(data,pos)
                fields.append((name,value))
                self.dyn.insert(0,(name,value))
            elif b&32:
                _,pos=self.integer(data,pos,5)
            else:
                idx,pos=self.integer(data,pos,4)
                if idx==0: name,pos=self.string(data,pos)
                else: name=self.get(idx)[0]
                value,pos=self.string(data,pos)
                fields.append((name,value))
        return fields

def frame(ftype,flags,sid,payload=b''):
    return struct.pack('>I',len(payload))[1:]+bytes([ftype,flags])+struct.pack('>I',sid&0x7fffffff)+payload

def read_exact(conn,n):
    data=b''
    while len(data)<n:
        chunk=conn.recv(n-len(data))
        if not chunk: raise EOFError
        data+=chunk
    return data

def read_frame(conn):
    hdr=read_exact(conn,9)
    length=int.from_bytes(hdr[:3],'big'); ftype,flags=hdr[3],hdr[4]
    sid=int.from_bytes(hdr[5:],'big')&0x7fffffff
    payload=read_exact(conn,length) if length else b''
    return ftype,flags,sid,payload

def enc_headers(fields):
    out=b''
    for name,value in fields:
        # literal without indexing, literal name
        out+=b'\x00'+bytes([len(name)])+name.encode()+bytes([len(value)])+value.encode()
    return out

state={'goaway':0,'refused':0,'conns':0}
lock=threading.Lock()

def handle_h2(conn):
    with lock: state['conns']+=1; conn_no=state['conns']
    dec=HpackDec()
    preface=read_exact(conn,24)
    assert preface==b'PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n', preface
    # server SETTINGS: initial window 65535 default; max frame 16384
    conn.sendall(frame(4,0,0,struct.pack('>HI',3,100)))
    send_window_stream={}
    conn_send_window=65535
    # We must read client SETTINGS/WINDOW_UPDATE/HEADERS/DATA and respond.
    # Track client receive windows for /big: stream window from client SETTINGS
    client_initial_window=65535
    pending={}  # sid -> dict(path, body bytearray, end)
    while True:
        try:
            ftype,flags,sid,payload=read_frame(conn)
        except EOFError:
            return
        if ftype==4:  # SETTINGS
            if not flags&1:
                for i in range(0,len(payload),6):
                    sid_,val=struct.unpack('>HI',payload[i:i+6])
                    if sid_==4: client_initial_window=val
                conn.sendall(frame(4,1,0))
        elif ftype==6:  # PING
            if not flags&1: conn.sendall(frame(6,1,0,payload))
        elif ftype==8:  # WINDOW_UPDATE
            inc=int.from_bytes(payload,'big')&0x7fffffff
            if sid==0: conn_send_window+=inc
            else: send_window_stream[sid]=send_window_stream.get(sid,client_initial_window)+inc
            # resume /big if waiting
            for psid,p in list(pending.items()):
                if p.get('big_remaining',0)>0:
                    conn_send_window,send_window_stream[psid]=send_big(conn,psid,p,conn_send_window,send_window_stream.get(psid,client_initial_window))
        elif ftype==1:  # HEADERS
            block=payload
            end_headers=flags&4; end_stream=flags&1
            while not end_headers:
                t2,f2,s2,p2=read_frame(conn)
                assert t2==9
                block+=p2; end_headers=f2&4
            fields=dict(dec.decode(block))
            path=fields.get(':path','/')
            print(f"conn{conn_no} stream{sid} {fields.get(':method')} {path}",flush=True)
            pending[sid]={'path':path,'body':bytearray(),'big_remaining':0}
            send_window_stream[sid]=client_initial_window
            if end_stream:
                conn_send_window=respond(conn,sid,path,b'',pending,conn_send_window,send_window_stream,client_initial_window)
        elif ftype==0:  # DATA
            p=pending.get(sid)
            if p is not None:
                p['body']+=payload
                # replenish client send windows
                conn.sendall(frame(8,0,0,struct.pack('>I',len(payload))))
                conn.sendall(frame(8,0,sid,struct.pack('>I',len(payload))))
                if flags&1:
                    conn_send_window=respond(conn,sid,p['path'],bytes(p['body']),pending,conn_send_window,send_window_stream,client_initial_window)
        elif ftype==7:  # GOAWAY
            return
        elif ftype==3:
            pass

def send_big(conn,sid,p,conn_window,stream_window):
    while p['big_remaining']>0:
        allowed=min(conn_window,stream_window,16384,p['big_remaining'])
        if allowed<=0: break
        chunk=b'y'*allowed
        p['big_remaining']-=allowed
        flags=1 if p['big_remaining']==0 else 0
        conn.sendall(frame(0,flags,sid,chunk))
        conn_window-=allowed; stream_window-=allowed
    return conn_window,stream_window

def respond(conn,sid,path,body,pending,conn_window,send_window_stream,client_initial_window):
    if path=='/hello':
        conn.sendall(frame(6,0,0,b'12345678'))  # PING, expect ACK
        hdr=enc_headers([(':status','200'),('content-type','text/plain'),('content-length','8')])
        conn.sendall(frame(1,4,sid,hdr))
        conn.sendall(frame(0,0,sid,b'hello h2'))
        tr=enc_headers([('x-trailer','yes')])
        conn.sendall(frame(1,4|1,sid,tr))
    elif path=='/echo':
        msg=str(len(body)).encode()
        hdr=enc_headers([(':status','200'),('content-length',str(len(msg)))])
        conn.sendall(frame(1,4,sid,hdr))
        conn.sendall(frame(0,1,sid,msg))
    elif path=='/goaway':
        with lock:
            state['goaway']+=1; n=state['goaway']
        if n==1:
            # GOAWAY last-stream below current, then close
            conn.sendall(frame(7,0,0,struct.pack('>II',sid-2,0)))
            raise EOFError
        msg=b'after goaway'
        hdr=enc_headers([(':status','200'),('content-length',str(len(msg)))])
        conn.sendall(frame(1,4,sid,hdr)); conn.sendall(frame(0,1,sid,msg))
    elif path=='/refused':
        with lock:
            state['refused']+=1; n=state['refused']
        if n==1:
            conn.sendall(frame(3,0,sid,struct.pack('>I',7)))  # REFUSED_STREAM
        else:
            msg=b'after refused'
            hdr=enc_headers([(':status','200'),('content-length',str(len(msg)))])
            conn.sendall(frame(1,4,sid,hdr)); conn.sendall(frame(0,1,sid,msg))
    elif path=='/big':
        total=2097152
        hdr=enc_headers([(':status','200'),('content-length',str(total))])
        conn.sendall(frame(1,4,sid,hdr))
        p=pending[sid]; p['big_remaining']=total
        conn_window,sw=send_big(conn,sid,p,conn_window,send_window_stream.get(sid,client_initial_window))
        send_window_stream[sid]=sw
    else:
        hdr=enc_headers([(':status','404'),('content-length','0')])
        conn.sendall(frame(1,4|1,sid,hdr))
    return conn_window

def handle_h1(conn):
    data=b''
    while b'\r\n\r\n' not in data:
        chunk=conn.recv(4096)
        if not chunk: return
        data+=chunk
    body=b'hello h1'
    conn.sendall(b'HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 8\r\nConnection: close\r\n\r\n'+body)

def serve(port,alpn,handler):
    ctx=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    import os
    base=os.environ.get('H2GATE_CERT_DIR','/tmp/h2gate')
    ctx.load_cert_chain(base+'/server.pem',base+'/server-key.pem')
    ctx.set_alpn_protocols(alpn)
    ctx.minimum_version=ssl.TLSVersion.TLSv1_3
    ls=socket.socket(); ls.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
    ls.bind(('127.0.0.1',port)); ls.listen(16)
    print(f"listening {port} {alpn}",flush=True)
    while True:
        raw,_=ls.accept()
        def run(raw=raw):
            try:
                conn=ctx.wrap_socket(raw,server_side=True)
                print(f"alpn selected {conn.selected_alpn_protocol()}",flush=True)
                handler(conn)
            except Exception as e:
                print("conn error",type(e).__name__,e,flush=True)
            finally:
                try: raw.close()
                except Exception: pass
        threading.Thread(target=run,daemon=True).start()

threading.Thread(target=serve,args=(18443,['h2','http/1.1'],handle_h2),daemon=True).start()
serve(18444,['http/1.1'],handle_h1)
