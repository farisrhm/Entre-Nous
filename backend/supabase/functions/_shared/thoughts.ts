export const thoughtLabels: Record<string, string> = {
  annoyed: "Tu m’énerves",
  thinking: "Je pense à toi",
  missing: "Tu me manques",
  reunion: "Hâte de te retrouver",
  courage: "Un peu de courage",
  goodnight: "Bonne nuit",
};
export function thoughtVariant(value: unknown): string {
  if (value === undefined) return "thinking";
  if (typeof value !== "string" || !Object.hasOwn(thoughtLabels, value)) throw Error("Attention invalide.");
  return value;
}
export function thoughtMessage(value: unknown, name: string, gender: string) {
  const variant = typeof value === "string" && Object.hasOwn(thoughtLabels, value) ? value : "thinking";
  switch (variant) {
    case "annoyed": return {title:"Tu m’énerves",body:`${name} : tu m’énerves`};
    case "missing": return {title:"Tu me manques",body:gender === "feminine" ? `${name} aimerait t’avoir près d’elle.` : gender === "masculine" ? `${name} aimerait t’avoir près de lui.` : `${name} aimerait être à tes côtés.`};
    case "reunion": return {title:"Hâte de te retrouver",body:`${name} a hâte de te revoir.`};
    case "courage": return {title:"Un peu de courage",body:`${name} t’envoie de la douceur pour ta journée.`};
    case "goodnight": return {title:"Bonne nuit",body:`Une dernière pensée ${/^[aeiouyhàâéèêëîïôùûü]/i.test(name) ? 'd’' : 'de '}${name} avant de dormir.`};
    default: return {title:`${name} pense à toi 🤍`,body:"Une petite pensée, juste pour toi."};
  }
}
