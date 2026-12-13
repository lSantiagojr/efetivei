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
Deno.test("valida o contrato e corta excesso",()=>{
  check(!parse("{") && !parse("{}"));
  const value = parse(JSON.stringify({formato:"efetivei-edital/1",ehEdital:true,
    orgao:"a".repeat(300),ano:"ano",extra:1,cargos:Array(31).fill({nome:"Cargo"})}));
  check(value.orgao.length===200 && value.ano===null && !value.extra && value.cargos.length===30);
});
Deno.test("não repassa erros do provedor",()=>{
  check(providerError(429)==="cota" && providerError(400)==="invalido" && providerError(503)==="rede");
});
