export const supplierSources=[
  {
    "key": "NEO-1557945316",
    "supplier": "NEO",
    "id": "1RG-62MyqAG7F_wCg-Wo8Oo6BOsFMuRWMNRgLbu5Vgtg",
    "gid": 1557945316,
    "tab": "FRONTAIS"
  },
  {
    "key": "NEO-2015207466",
    "supplier": "NEO",
    "id": "1RG-62MyqAG7F_wCg-Wo8Oo6BOsFMuRWMNRgLbu5Vgtg",
    "gid": 2015207466,
    "tab": "BATERIAS"
  },
  {
    "key": "NEO-288928999",
    "supplier": "NEO",
    "id": "1RG-62MyqAG7F_wCg-Wo8Oo6BOsFMuRWMNRgLbu5Vgtg",
    "gid": 288928999,
    "tab": "ACESSÓRIO"
  },
  {
    "key": "NEO-850618770",
    "supplier": "NEO",
    "id": "1RG-62MyqAG7F_wCg-Wo8Oo6BOsFMuRWMNRgLbu5Vgtg",
    "gid": 850618770,
    "tab": "TAMPA TRASEIRA - ARO - CARCAÇA - CHASSI 1"
  },
  {
    "key": "NEO-801364077",
    "supplier": "NEO",
    "id": "1RG-62MyqAG7F_wCg-Wo8Oo6BOsFMuRWMNRgLbu5Vgtg",
    "gid": 801364077,
    "tab": "MAQUINÁRIOS / FERRAMENTAS / INSUMOS"
  },
  {
    "key": "iNNOVA-0",
    "supplier": "iNNOVA",
    "id": "1m62UxXBroRTwkip171jz3szBetdzMkLnX-1i80-wZng",
    "gid": 0,
    "tab": "Samsung Frontal"
  },
  {
    "key": "iNNOVA-1982210911",
    "supplier": "iNNOVA",
    "id": "1m62UxXBroRTwkip171jz3szBetdzMkLnX-1i80-wZng",
    "gid": 1982210911,
    "tab": "iPhone Frontal"
  },
  {
    "key": "iNNOVA-1223335283",
    "supplier": "iNNOVA",
    "id": "1m62UxXBroRTwkip171jz3szBetdzMkLnX-1i80-wZng",
    "gid": 1223335283,
    "tab": "Motorola Frontal"
  },
  {
    "key": "iNNOVA-1229092447",
    "supplier": "iNNOVA",
    "id": "1m62UxXBroRTwkip171jz3szBetdzMkLnX-1i80-wZng",
    "gid": 1229092447,
    "tab": "Xiaomi"
  },
  {
    "key": "iNNOVA-871652567",
    "supplier": "iNNOVA",
    "id": "1m62UxXBroRTwkip171jz3szBetdzMkLnX-1i80-wZng",
    "gid": 871652567,
    "tab": "Frontal Infinix / Realme e LG"
  },
  {
    "key": "iNNOVA-994251400",
    "supplier": "iNNOVA",
    "id": "1m62UxXBroRTwkip171jz3szBetdzMkLnX-1i80-wZng",
    "gid": 994251400,
    "tab": "Baterias "
  }
];
export function parseSupplierCsv(text:string):string[][] {
 if(text.length>2000000||text.trimStart().startsWith('<'))throw new Error('Fonte não é CSV');
 const rows:string[][]=[];let row:string[]=[];let cell='';let quoted=false;
 const pushCell=()=>{if(row.length>=60)throw new Error('Muitas colunas');row.push(cell.slice(0,2000));cell='';};
 const pushRow=()=>{pushCell();if(rows.length>=20000)throw new Error('Muitas linhas');rows.push(row);row=[];};
 for(let i=0;i<text.length;i++){
  const c=text[i];
  if(c==='"'){if(quoted&&text[i+1]==='"'){cell+='"';i++;}else quoted=!quoted;}
  else if(c===','&&!quoted)pushCell();
  else if((c==='\n'||c==='\r')&&!quoted){if(c==='\r'&&text[i+1]==='\n')i++;pushRow();}
  else cell+=c;
 }
 if(quoted)throw new Error('CSV incompleto');if(cell||row.length)pushRow();return rows;
}
export async function readSupplierSheet(key:string){
 const source=supplierSources.find(s=>s.key===key);if(!source)throw new Error('Fonte inválida');
 // Fixed user-authorized IDs only; no arbitrary URLs or credentials.
 const response=await fetch('https://docs.google.com/spreadsheets/d/'+source.id+'/export?format=csv&gid='+source.gid,{signal:AbortSignal.timeout(12000),headers:{Accept:'text/csv'},cache:'no-store'});
 if(!response.ok||!response.body)throw new Error('Planilha indisponível');
 const reader=response.body.getReader();let bytes=0;const chunks:Uint8Array[]=[];
 try{while(true){const {done,value}=await reader.read();if(done)break;bytes+=value.byteLength;if(bytes>2000000)throw new Error('Planilha acima do limite');chunks.push(value);}}finally{await reader.cancel();}
 const data=new Uint8Array(bytes);let offset=0;for(const chunk of chunks){data.set(chunk,offset);offset+=chunk.byteLength;}
 return {source,rows:parseSupplierCsv(new TextDecoder().decode(data)),observedAt:new Date().toISOString()};
}
