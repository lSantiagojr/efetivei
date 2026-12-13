export function excerpt(text, limit) {
  if (text.length <= limit) return text;
  const head = Math.floor(limit / 3);
  let result = text.slice(0, head);
  for (const page of text.slice(head).split("\f")) {
    if (/conte[uú]do program[aá]tico|anexo/i.test(page)) {
      result += "\f" + page.slice(0, limit - result.length);
      if (result.length >= limit) break;
    }
  }
  return result.slice(0, limit);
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
