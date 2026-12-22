import {telefoneValido,notasComTelefone,separarTelefone} from '../../../lib/telefones';
import type {APIRoute} from 'astro';
import {documentoValido} from '../../../lib/documento';
export const prerender=false;

export const POST:APIRoute=async({request,locals})=>{
 const client=locals.staffClient;
 const reply=(message:string,status:number,id?:string)=>Response.json({message,id},{status,headers:{'Cache-Control':'private, no-store'}});
 if(!locals.staff||!client)return reply('Entre novamente.',401);
 const form=await request.formData().catch(()=>null);
 const get=(key:string)=>String(form?.get(key)??'').trim();
 const name=get('name'),phone=get('phone'),type=get('type'),pj=type==='company';
 const target=get('target');
 const mode=get('mode');
 const validTarget=/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i;
 if(mode && (!validTarget.test(target)||!['load','edit'].includes(mode)))return reply('Cadastro inválido.',400);
 const access=await client.rpc('alpha_reception_options',{customer:null});
 if(!access.data)return reply('Recebimento indisponível para esta sessão.',403);
 if(mode==='load'){
   const {data:p}=await client.rpc('alpha_customer_profile',{target});
   if(!p?.can_edit||p.archived)return reply('Edição indisponível para este cadastro ou perfil.',403);
   const f=p.fields;
   const {notes,phone2}=separarTelefone(f.notes);
   const values={name:p.name,phone:'+'+p.whatsapp,phone2,type:f.type||'individual',
     cpf:f.cpf,cnpj:f.cnpj,company:f.company,email:f.email,address:f.address,city:f.city,cep:f.cep,
     ie:notes.match(/^IE: (.*)$/m)?.[1],contact:notes.match(/^Contato: (.*)$/m)?.[1]};
   return Response.json({values,revision:p.revision},{headers:{'Cache-Control':'private, no-store'}});
 }
 const phone2=get('phone2');
 if(!telefoneValido(phone))return reply('Confira o telefone 1 com DDD.',400);
 if(phone2&&!telefoneValido(phone2))return reply('Confira o telefone 2 com DDD ou deixe vazio.',400);
 const fields={
  type,cpf:pj?'':get('cpf'),cnpj:pj?get('cnpj'):'',email:get('email'),
  address:[get('address'),get('number'),get('district'),get('uf').toUpperCase()].filter(Boolean).join(', '),
  city:get('city'),cep:get('cep'),company:pj?get('company'):'',
  notes:notasComTelefone(phone2,pj?[get('ie')&&'IE: '+get('ie'),get('contact')&&'Contato: '+get('contact')].filter(Boolean).join('\n'):'')
 };
 if(!['individual','company'].includes(type)||name.length<2||name.length>120||
    !documentoValido(pj?fields.cnpj:fields.cpf,pj)||
    (fields.email&&!/^[^\s@]+@[^\s@]+[.][^\s@]+$/.test(fields.email))||
    (fields.cep&&!/^\d{5}-?\d{3}$/.test(fields.cep))||
    (get('uf')&&!/^[a-z]{2}$/i.test(get('uf')))||
    Object.entries(fields).some(([key,value])=>value.length>(key==='notes'?1000:240)))
   return reply('Confira o documento, o contato e o endereço (até 240 caracteres).',400);
 if(!target){
   const created=await client.rpc('alpha_create_customer',{customer_name:name,phone});
   if(!created.data)return created.error?.code==='23505'
    ?reply('Cliente já cadastrado. Localize-o pela busca.',409)
    :reply('Não foi possível cadastrar. Confira o nome e o WhatsApp.',400);
   return reply('Cliente criado.',201,created.data);
 }
 if(!/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(target))return reply('Cadastro inválido.',400);
 const {data:current}=await client.rpc('alpha_customer_profile',{target});
 if(!current||current.archived)return reply('Não foi possível consultar o cadastro.',409);
 if(mode==='edit'){
   if(!current.can_edit)return reply('Seu perfil não permite editar clientes.',403);
   if(get('revision')!==String(current.revision))return reply('O cadastro mudou. Feche e abra a edição novamente.',409);
   const prior=separarTelefone(current.fields.notes).notes;
   const other=prior.split('\n').filter(line=>!current.fields.type || current.fields.type!=='company'||!/^(IE|Contato): /.test(line)).join('\n');
   fields.notes=[fields.notes,other].filter(Boolean).join('\n');
   if(fields.notes.length>1000)return reply('As observações excedem o limite. Revise a ficha do cliente.',400);
   const {error}=await client.rpc('alpha_update_customer',{target,expected:current.revision,action:'edit',customer_name:name,phone,fields:{...current.fields,...fields}});
   if(error)return reply(error.code==='23505'?'Já existe um cadastro com esse nome e telefone.':error.code==='PT409'?'Cadastro alterado. Reabra a edição.':'Não foi possível salvar as alterações.',409);
   return reply('Cliente atualizado.',200,target);
 }
 const digits=phone.replace(/\D/g,'');
 const normalized=!phone.startsWith('+')&&digits.length<=11?'55'+digits:digits;
 if(current.name.trim().replace(/\s+/g,' ')!==name.replace(/\s+/g,' ')||current.whatsapp.replace(/\D/g,'')!==normalized)return reply('O cadastro mudou. Confira a ficha do cliente.',409);
 if(Object.entries(fields).every(([k,v])=>current.fields[k]===v))return reply('Perfil já salvo.',200,target);
 if(!current.can_edit)return reply('Seu acesso não permite editar o perfil. Peça ajuda a um responsável.',403);
 if(current.revision!==0||Object.keys(current.fields).length)return reply('O perfil mudou. Confira a ficha antes de editar.',409);
 const {error}=await client.rpc('alpha_update_customer',{target,expected:current.revision,action:'edit',customer_name:name,phone,fields});
 if(error)return reply(error.code==='PT409'?'O cadastro mudou. Confira a ficha.':'Não foi possível salvar o perfil.',409);
 return reply('Perfil salvo.',200,target);
};