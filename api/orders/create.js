import {adminClient,requireUser,method,sendError} from '../_lib/server.js';
const catalog={
 'wa-review-guide':{name:'Panduan Tinjau Akun WhatsApp',price:10000,allowed:['phone','issue','details']},
 'google-recovery-guide':{name:'Panduan Pemulihan Google',price:12000,allowed:['email','access','details']},
 'security-checkup':{name:'Audit Checklist Keamanan',price:15000,allowed:['platform','symptoms']},
 'public-info-review':{name:'Review Informasi Publik',price:20000,allowed:['source','purpose']}
};
export default async function handler(req,res){try{method(req,'POST');const db=adminClient();const user=await requireUser(req,db);const service=catalog[req.body?.serviceId];if(!service)throw Object.assign(new Error('Layanan tidak tersedia.'),{status:400});const input=req.body?.formData||{};const clean={};for(const key of service.allowed){if(typeof input[key]==='string'&&input[key].trim())clean[key]=input[key].trim().slice(0,1500)}if(!Object.keys(clean).length)throw Object.assign(new Error('Data permintaan belum diisi.'),{status:400});const {data,error}=await db.rpc('og_create_service_order',{p_user_id:user.id,p_service_id:req.body.serviceId,p_service_name:service.name,p_price:service.price,p_form_data:clean});if(error){if(error.message?.includes('INSUFFICIENT_BALANCE'))throw Object.assign(new Error('Saldo kamu tidak mencukupi. Silakan isi saldo terlebih dahulu.'),{status:409});throw error}return res.status(200).json({message:'Permintaan berhasil dicatat. Tim akan meninjau detailnya.' ,orderId:data})}catch(e){sendError(res,e)}}
