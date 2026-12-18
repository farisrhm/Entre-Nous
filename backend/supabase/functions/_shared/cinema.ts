export function positiveId(value: unknown): number {
 if(typeof value !== 'number' || !Number.isSafeInteger(value) || value<=0 || value>2147483647) throw Error('Film invalide.');
 return value;
}
const text=(v:unknown,n:number)=>typeof v==='string'?v.slice(0,n):'';
const image=(v:unknown)=>typeof v==='string' && /^\/[a-zA-Z0-9_-]+\.(jpg|png|webp)$/.test(v)?v:null;
export function movieData(raw: Record<string,unknown>) {
 return {id:positiveId(raw.id),title:text(raw.title,300)||text(raw.original_title,300),overview:text(raw.overview,8000),poster_path:image(raw.poster_path),backdrop_path:image(raw.backdrop_path),year:text(raw.release_date,10).slice(0,4),runtime:typeof raw.runtime==='number' && raw.runtime>0 && raw.runtime<10000?Math.round(raw.runtime):null,genres:Array.isArray(raw.genres)?raw.genres.slice(0,20).map(g=>text((g as Record<string,unknown>).name,80)).filter(Boolean):[],adult:raw.adult===true};
}
export function cinemaRequest(body: Record<string,unknown>) {
 if(body.action==='refresh')return {action:'refresh' as const};
 if(body.action==='search') {
  const query=text(body.query,101).trim(); const page=body.page??1;
  if(query.length<2||query.length>100||typeof page!=='number'||!Number.isInteger(page)||page<1||page>20) throw Error('Recherche invalide.');
  return {action:'search' as const,query,page};
 }
 if(body.action==='add'||body.action==='details') return {action:body.action,id:positiveId(body.id)};
 throw Error('Action inconnue.');
}
