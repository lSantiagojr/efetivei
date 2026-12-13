export function excerpt(text, limit) {
  if (text.length <= limit) return text;
  const head = Math.floor(limit / 3);
  let result = text.slice(0, head);
  const annex = /^(?:anexo(?:\s+(?:[ivxlcdm]+|\d+|[a-z])\b|\s*[:–—-]|\s*$)|(?:do\s+)?conte[uú]do program[aá]tico\b)/i;
  const section = /^(?:(?:cap[ií]tulo|se[çc][ãa]o|ap[eê]ndice)\b|edital\s+(?:n[º°o.]|de abertura)|(?:das? |dos? )?(?:inscri[çc][õo]es|disposi[çc][õo]es|recursos|resultados?|convoca[çc][ãa]o|cronograma)\b)/i;
  let inAnnex = false;
  let offset = 0;
  for (const page of text.split("\f")) {
    const segments = [];
    let start = inAnnex ? 0 : null;
    for (const line of page.matchAll(/^[^\n]+/gm)) {
      const title = line[0].trimStart().replace(/^\d+(?:\.\d+)*[.)]?\s+/, "");
      if (annex.test(title)) {
        start ??= line.index;
      } else if (start !== null && section.test(title)) {
        segments.push([start, line.index]);
        start = null;
      }
    }
    inAnnex = start !== null;
    if (inAnnex) segments.push([start, page.length]);
    for (const [from, to] of segments) {
      const begin = Math.max(from, head - offset);
      if (begin >= to) continue;
      if (offset + begin !== head) result += "\f";
      result += page.slice(begin, begin + Math.min(to - begin, limit - result.length));
      if (result.length >= limit) return result;
    }
    offset += page.length + 1;
  }
  return result;
}

export function providerError(status) {
  if (status === 429) return "cota";
  return status >= 500 ? "rede" : "invalido";
}

const text = {type:"STRING",nullable:true};
const integer = {type:"INTEGER",nullable:true};
const boolean = {type:"BOOLEAN",nullable:true};
const list = items => ({type:"ARRAY", items});
const object = properties => ({type:"OBJECT", properties});
export const schema = {
  ...object({
    formato:{type:"STRING",enum:["efetivei-edital/1"]},
    ehEdital:{type:"BOOLEAN"},
    orgao:text, concurso:text, banca:text, ano:integer, dataProva:text,
    inscricoes:{...object({inicio:text,fim:text}),nullable:true},
    cargos:list(object({
      nome:text,nivel:{...text,enum:["fundamental","medio","superior"]},
      vagas:integer,redacao:boolean,duracaoMinutos:integer,
      materias:list(object({nome:text,questoes:integer,topicos:list(text)}))
    })),
    trechos:object({banca:text,dataProva:text}),
  }),
  required:["formato","ehEdital","cargos"],
};

function sanitize(value, rule) {
  switch (rule.type) {
    case "OBJECT":
      if (!value || typeof value !== "object" || Array.isArray(value)) return null;
      return Object.fromEntries(Object.entries(rule.properties).map(([key, field]) =>
        [key,sanitize(value[key],field)]));
    case "ARRAY": {
      const max = rule === schema.properties.cargos ? 30 :
        rule.items === text ? 80 : 40;
      return Array.isArray(value) ?
        value.slice(0,max).map(v=>sanitize(v,rule.items)).filter(v=>v!==null) : [];
    }
    case "STRING": return typeof value === "string" ? value.slice(0,200) : null;
    case "INTEGER": return Number.isSafeInteger(value) ? value : null;
    case "BOOLEAN": return typeof value === "boolean" ? value : null;
  }
}

export function parse(raw) {
  try {
    const data = sanitize(JSON.parse(raw),schema);
    if (data?.formato === "efetivei-edital/1" && data.ehEdital === true &&
        data.cargos.length) return data;
  } catch { /* Saída incompleta. */ }
  return null;
}
