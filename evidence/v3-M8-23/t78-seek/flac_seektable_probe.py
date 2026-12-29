import asyncio, io, struct, collections
from pymobiledevice3.lockdown import create_using_usbmux
from pymobiledevice3.services.house_arrest import HouseArrestService

def parse_flac(head):
    if not head.startswith(b'fLaC'): return None
    off=4; out={'sr':None,'total':None,'seekpoints':0,'types':[]}
    while off+4<=len(head):
        h=head[off:off+4]; last=h[0]>>7; typ=h[0]&0x7f; ln=int.from_bytes(h[1:4],'big'); data=head[off+4:off+4+ln]
        out['types'].append(typ)
        if typ==0 and len(data)>=34:
            out['sr']=data[10]<<12|data[11]<<4|data[12]>>4
            out['total']=(data[13]&0x0f)<<32|int.from_bytes(data[14:18],'big')
        if typ==3: out['seekpoints']=ln//18
        off+=4+ln
        if last: break
    return out

async def main():
    lockdown = await create_using_usbmux()
    svc = await HouseArrestService.create(lockdown=lockdown, bundle_id='com.jz.musichelper', documents_only=False)
    try:
        names = await svc.listdir('Documents/Download/Music')
        flacs = [n for n in names if n.lower().endswith('.flac')]
        rows=[]
        for n in flacs:
            try:
                h = await svc.fopen('Documents/Download/Music/'+n, 'r')
                head = await svc.fread(h, 65536)
                await svc.fclose(h)
            except Exception as e:
                continue
            info=parse_flac(head)
            if info and info['sr'] and info['total']:
                dur=info['total']/info['sr']
                rows.append((dur, info['seekpoints'], (dur/info['seekpoints'] if info['seekpoints'] else None), n))
        print('flacs',len(flacs),'parsed',len(rows))
        c=collections.Counter()
        for dur,sp,gap,n in rows:
            bucket = 'none' if sp==0 else ('<=1s' if gap<=1.5 else ('<=3s' if gap<=3 else ('<=6s' if gap<=6 else ('<=12s' if gap<=12 else '>12s'))))
            c[bucket]+=1
        print('seektable gap buckets', c)
        for r in sorted(rows, key=lambda x: (x[2] if x[2] is not None else 1e9))[-20:]:
            print(round(r[0],1),'s',r[1],'pts', 'gap', round(r[2],2) if r[2] else None, r[3])
    finally:
        await svc.close()

asyncio.run(main())

