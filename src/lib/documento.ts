export function documentoValido(raw:string,pj:boolean){
 if(!raw.trim())return true;
 if(/[^0-9. /-]/.test(raw))return false;
 const digits=raw.replace(/[^0-9]/g,'').split('').map(Number);
 if(digits.length!==(pj?14:11)||new Set(digits).size===1)return false;
 return [digits.length-2,digits.length-1].every(n=>{
  const mod=digits.slice(0,n).reduce((sum,d,i)=>sum+d*(pj?(n-i-1)%8+2:n-i+1),0)%11;
  return digits[n]===(mod<2?0:11-mod);
 });
}