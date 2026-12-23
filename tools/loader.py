"""Pass an async exchange(bytes) returning simultaneous SPI receive bytes."""
def write_word(i,w):
    return bytes([16,i])+w.to_bytes(4,"big")

class Loader:
    def __init__(self,exchange):
        self.send = exchange

    async def status(self):
        flags,code,pc = (await self.send(bytes([19,0,0,0])))[1:]
        return flags,code,pc

    async def abort(self):
        await self.send(bytes([33]))

    async def read(self,index):
        if index not in range(8):
            raise ValueError(index)
        return (await self.send(bytes([18,index,0])))[2]

    async def load(self,image,regs=None,entry=0):
        words = [int.from_bytes(image[i:i+4],"big") for i in range(0,len(image),4)]
        if len(image)%4 or not 0<=entry<len(words)<=64:
            raise ValueError("bad image or entry")
        regs = regs or {}
        if any(i not in range(8) or b not in range(256) for i,b in regs.items()):
            raise ValueError("bad register")
        if (await self.status())[0]&1:
            raise RuntimeError("busy")
        await self.abort()
        for cmd in (34,35):
            await self.send(bytes([cmd]))
        for i,w in enumerate(words):
            await self.send(write_word(i,w))
        for i,b in regs.items():
            await self.send(bytes([17,i,b]))
            if await self.read(i)!=b:
                raise RuntimeError("register mismatch")
        if (await self.status())[0]!=16:
            raise RuntimeError("load failed")
        await self.send(bytes([32,entry]))
