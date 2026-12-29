import numpy as np, soundfile as sf
from scipy import signal
from scipy.signal import fftconvolve
SR=16000
def mel_fb(n_mels=40, n_fft=1024, sr=SR, fmin=60, fmax=7500):
    def hz2mel(f): return 2595*np.log10(1+f/700)
    def mel2hz(m): return 700*(10**(m/2595)-1)
    mels=np.linspace(hz2mel(fmin),hz2mel(fmax),n_mels+2)
    hz=mel2hz(mels); bins=np.floor((n_fft+1)*hz/sr).astype(int)
    fb=np.zeros((n_mels,n_fft//2+1))
    for i in range(1,n_mels+1):
        l,c,r=bins[i-1],bins[i],bins[i+1]
        if c>l: fb[i-1,l:c]=(np.arange(l,c)-l)/(c-l)
        if r>c: fb[i-1,c:r]=(r-np.arange(c,r))/(r-c)
    return fb
FB=mel_fb()
def feats(path):
    x,sr=sf.read(path,dtype='float32')
    if x.ndim>1: x=x.mean(1)
    if sr!=SR:
        x=signal.resample_poly(x,SR,sr)
    f,t,S=signal.stft(x,fs=SR,nperseg=1024,noverlap=768,window='hann')
    mag=np.abs(S)
    mel=FB@mag
    lm=np.log1p(mel*10)
    # spectral flux-ish: log mel + diff
    d=np.diff(lm,axis=1,prepend=lm[:,:1])
    return lm, d, t[0], t[1]-t[0]
def query_rec_path(path):
    return feats(path)
def match(rec_path, ref_path, centers, half=1.5):
    R,dR,_,hop=feats(rec_path)
    F,dF,_,_=feats(ref_path)
    Rf=np.concatenate([R,dR],0); Ff=np.concatenate([F,dF],0)
    # global normalize ref per band
    Fn=(Ff-Ff.mean(axis=1,keepdims=True))/(Ff.std(axis=1,keepdims=True)+1e-6)
    hop=hop
    w=int(round(2*half/hop)); hw=w//2
    out=[]
    for c in centers:
        i=int(round(c/hop))
        if i-hw<0 or i+hw>Rf.shape[1]: continue
        q=Rf[:,i-hw:i+hw]
        # energy gate
        energy=float(np.abs(q).mean())
        qn=(q-q.mean(axis=1,keepdims=True))/(q.std(axis=1,keepdims=True)+1e-6)
        score=np.zeros(Fn.shape[1]-w+1)
        for b in range(Fn.shape[0]):
            score+=fftconvolve(Fn[b], qn[b][::-1], mode='valid')
        # normalize score by bands & window
        k=int(np.argmax(score))
        best=(k+w/2)*hop
        out.append((c,best,float(score[k]/Fn.shape[0]/w),energy))
    return out,hop
if __name__=='__main__':
    import sys
    rec=sys.argv[1]
    for tag,ref,a,b in [('bi','.tmp_t78/bielikai.wav',6,43),('mei','.tmp_t78/meinan.wav',44,67),('tim','.tmp_t78/timber.wav',74,117)]:
        centers=list(range(a,b+1))
        out,hop=match(rec,ref,centers)
        print('===',tag,'hop',round(hop,4))
        for c,best,sc,en in out:
            print(f'{c:3d}s -> ref {best:7.2f}s score {sc:5.2f} energy {en:5.2f}')
