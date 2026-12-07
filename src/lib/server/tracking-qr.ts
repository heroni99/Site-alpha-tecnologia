// QR Code Model 2, version 6-L, byte mode, mask 0.
// Version 6-L has two equal Reed–Solomon blocks of 68 data bytes and 18 parity bytes.
const matrixSize = 41;
const dataCapacity = 136;
const blockSize = 68;
const paritySize = 18;

function multiply(x: number, y: number) {
  let result = 0;
  for (let bit = 7; bit >= 0; bit--) {
    result = (result << 1) ^ ((result >>> 7) * 0x11d);
    result ^= x * ((y >>> bit) & 1);
  }
  return result;
}

function parity(block: number[]) {
  const generator = new Array<number>(paritySize).fill(0);
  generator[paritySize - 1] = 1;
  let root = 1;
  for (let i = 0; i < paritySize; i++) {
    for (let j = 0; j < paritySize; j++) {
      generator[j] = multiply(generator[j],root) ^ (generator[j + 1] ?? 0);
    }
    root = multiply(root,2);
  }
  const output = new Array<number>(paritySize).fill(0);
  for (const value of block) {
    const factor = value ^ output[0];
    output.shift();
    output.push(0);
    for (let i = 0; i < paritySize; i++) output[i] ^= multiply(generator[i],factor);
  }
  return output;
}

export function trackingQrMatrix(value: string) {
  const bytes = new TextEncoder().encode(value);
  if (bytes.length > 134 || bytes.some(byte => byte > 127)) return null;
  const bits: number[] = [];
  function append(value: number, count: number) {
    for (let i = count - 1; i >= 0; i--) bits.push((value >>> i) & 1);
  }
  append(4,4);
  append(bytes.length,8);
  for (const byte of bytes) append(byte,8);
  append(0,Math.min(4,dataCapacity*8-bits.length));
  append(0,(8-bits.length%8)%8);
  const data: number[] = [];
  for (let i = 0; i < bits.length; i += 8) {
    data.push(bits.slice(i,i+8).reduce((byte,bit)=>(byte<<1)|bit,0));
  }
  for (let i=0; data.length < dataCapacity; i++) data.push(i%2===0 ? 0xec : 0x11);
  const blocks = [data.slice(0,blockSize),data.slice(blockSize)];
  const corrections = blocks.map(parity);
  const words: number[] = [];
  for (let i=0;i<blockSize;i++) words.push(blocks[0][i],blocks[1][i]);
  for (let i=0;i<paritySize;i++) words.push(corrections[0][i],corrections[1][i]);

  const modules = Array.from({length:matrixSize},()=>Array<boolean>(matrixSize).fill(false));
  const reserved = Array.from({length:matrixSize},()=>Array<boolean>(matrixSize).fill(false));
  function place(x: number,y: number,dark: boolean) {
    if (x<0||y<0||x>=matrixSize||y>=matrixSize) return;
    modules[y][x]=dark;
    reserved[y][x]=true;
  }
  for (let i=0;i<matrixSize;i++) {
    place(6,i,i%2===0);
    place(i,6,i%2===0);
  }
  const opposite=matrixSize-4;
  for (const [x,y] of [[3,3],[opposite,3],[3,opposite]]) {
    for (let dy=-4;dy<=4;dy++) for (let dx=-4;dx<=4;dx++) {
      const distance=Math.max(Math.abs(dx),Math.abs(dy));
      place(x+dx,y+dy,distance!==2&&distance!==4);
    }
  }
  for(let dy=-2;dy<=2;dy++) for(let dx=-2;dx<=2;dx++) {
    place(34+dx,34+dy,Math.max(Math.abs(dx),Math.abs(dy))!==1);
  }
  const format=0x77c4; // 01 (level L), 000 (mask 0), BCH and format mask.
  const formatBit=(bit:number)=>((format>>>bit)&1)===1;
  for(let i=0;i<=5;i++) place(8,i,formatBit(i));
  place(8,7,formatBit(6));
  place(8,8,formatBit(7));
  place(7,8,formatBit(8));
  for(let i=9;i<15;i++) place(14-i,8,formatBit(i));
  for(let i=0;i<8;i++) place(matrixSize-1-i,8,formatBit(i));
  for(let i=8;i<15;i++) place(8,matrixSize-15+i,formatBit(i));
  place(8,matrixSize-8,true);

  let bit=0;
  for(let x=matrixSize-1;x>=1;x-=2) {
    if(x===6) x=5;
    const upward=((x+1)&2)===0;
    for(let i=0;i<matrixSize;i++) {
      const y=upward?matrixSize-1-i:i;
      for(let dx=0;dx<2;dx++) {
        const column=x-dx;
        if(reserved[y][column]) continue;
        const dark=((words[bit>>>3]??0) >>> (7-(bit&7))) & 1;
        modules[y][column]=(dark===1)!==((y+column)%2===0);
        bit++;
      }
    }
  }
  return modules;
}

export function trackingQrPath(value: string) {
  const matrix=trackingQrMatrix(value);
  return matrix?.flatMap((row,y)=>row.flatMap((dark,x)=>dark ? ['M'+(x+4)+' '+(y+4)+'h1v1h-1z'] : [])).join('') ?? null;
}
