import {excerpt,parse,providerError} from "./logic.js";

function check(ok) {
  if (!ok) throw Error("Resultado inesperado");
}
Deno.test("corta mantendo o começo e o anexo",()=>{
  const text = "Edital inicial" + "x".repeat(200) + "\fAnexo I\fConteúdo programático";
  const cut = excerpt(text,60);
  check(cut.length<=60 && cut.startsWith("Edital") && cut.includes("Anexo I") &&
        cut.includes("Conteúdo"));
  check(excerpt("abc",5)==="abc");
});
Deno.test("mantém as páginas consecutivas até o cabeçalho seguinte ou o limite", () => {
  const text = [
    "Edital inicial " + "x".repeat(300),
    "Anexo I — Conteúdo programático\nLíngua Portuguesa",
    "Interpretação de texto",
    "Conhecimentos específicos\nInformática",
    "12. Das disposições finais\nTexto de outra seção " + "x".repeat(300),
  ].join("\f");
  const cut = excerpt(text, 220);
  check(cut.includes("Língua Portuguesa\fInterpretação de texto\fConhecimentos específicos"));
  check(!cut.includes("disposições finais") && !cut.includes("outra seção"));
  const shorter = excerpt(text, 110);
  check(shorter.length === 110 && shorter.includes("Interpretação"));
});
Deno.test("encontra o cabeçalho mesmo quando o corte inicial cai na página do anexo", () => {
  const text = "Edital\fAnexo I\n" + "Questões de análise. ".repeat(20) +
    "\fPrática de redação\nCapítulo II\nDisposições finais";
  const cut = excerpt(text, 90);
  check(cut.length === 90 && cut === text.slice(0, 90));
});
Deno.test("encerra o recorte quando outra seção começa na mesma página", () => {
  const text = "Edital inicial " + "x".repeat(400) +
    "\fAnexo\nMatérias da prova\fQuestões de interpretação\nSeção IV\nRegras da inscrição";
  const cut = excerpt(text, 180);
  check(cut.includes("Questões de interpretação") && !cut.includes("Seção IV"));
});
Deno.test("valida o contrato e corta excesso",()=>{
  check(!parse("{") && !parse("{}"));
  const value = parse(JSON.stringify({formato:"efetivei-edital/1",ehEdital:true,
    orgao:"a".repeat(300),ano:"ano",extra:1,cargos:Array(31).fill({nome:"Cargo"})}));
  check(value.orgao.length===200 && value.ano===null && !value.extra && value.cargos.length===30);
});
Deno.test("não repassa erros do provedor",()=>{
  check(providerError(429)==="cota" && providerError(400)==="invalido" && providerError(503)==="rede");
});
