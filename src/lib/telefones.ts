export function telefoneValido(value:string){
 return /^[+0-9(). -]{10,40}$/.test(value) && /^\d{10,15}$/.test(value.replace(/\D/g,''));
}

// O perfil tem chaves fechadas. O telefone alternativo fica em uma linha interna.
export function separarTelefone(notes=''){
 const match=/^Telefone 2: ([+0-9(). -]{10,40})(?:\r?\n|$)/.exec(notes);
 return match ? {phone2:match[1],notes:notes.slice(match[0].length)} : {phone2:'',notes};
}
export function notasComTelefone(phone2:string,notes=''){
 return [phone2 && 'Telefone 2: '+phone2,notes].filter(Boolean).join('\n');
}
