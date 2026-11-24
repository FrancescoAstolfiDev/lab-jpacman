class JRandom:
    def __init__(s,seed): s.seed=(seed ^ 0x5DEECE66D) & ((1<<48)-1)
    def next(s,bits):
        s.seed=(s.seed*0x5DEECE66D+0xB) & ((1<<48)-1); r=s.seed>>(48-bits)
        return r
    def nextDouble(s): return ((s.next(26)<<27)+s.next(27))*(2.0**-53)
def count(p,n,seed=42):
    r=JRandom(seed); return sum(r.nextDouble()<p for _ in range(n))
if __name__=='__main__':
    for p,n,obs in [(0.0001,3019,0),(0.001,3296,3),(0.01,3018,29),(0.1,2571,212),(0.2,2815,517),(0.5,3131,1547),(0.6,3272,1939),(0.7,3114,2146),(0.8,3522,2817),(0.9,3642,3290),(0.2,3212,595),(0.2,3182,590),(0.2,2785,510)]:
        print(p,n,obs,count(p,n))
