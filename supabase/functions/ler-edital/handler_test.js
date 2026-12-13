import { createHandler } from "./handler.ts";
import assert from "node:assert/strict";

const userId = "31d705c8-6a1f-4a7b-b6ac-df0cb89b0943";
const text = "Edital público";
const hash = Array.from(
  new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text))),
  (byte) => byte.toString(16).padStart(2, "0"),
).join("");
const result = { formato: "efetivei-edital/1", ehEdital: true, cargos: [{ nome: "Analista" }] };

function fixtures({ cached = null, quota = "ok" } = {}) {
  const tokens = [], reservations = [];
  let generations = 0;
  const env = {
    SUPABASE_PUBLISHABLE_KEYS: '{"default":"sb_publishable_teste"}',
    GEMINI_MODEL: "modelo-teste", GEMINI_API_KEY: "chave-teste",
  };
  const handler = createHandler((key) => env[key] ?? "", () => ({
    auth: {
      getUser: (token) => {
        tokens.push(token);
        return token === "token-de-sessao"
          ? { data: { user: { id: userId } }, error: null }
          : { data: { user: null }, error: "inválido" };
      },
    },
    from: () => ({
      select: () => ({ eq: () => ({ maybeSingle: () => ({ data: cached }) }) }),
      insert: () => ({}),
    }),
    rpc: (name, args) => {
      reservations.push({ name, args });
      return { data: quota };
    },
  }), () => {
    generations++;
    return Response.json({ candidates: [{ content: { parts: [{ text: JSON.stringify(result) }] } }] });
  });
  function request(extra = {}) {
    return handler(new Request("https://teste.invalid/functions/v1/ler-edital", {
      method: "POST",
      headers: {
        apikey: "sb_publishable_teste",
        authorization: "Bearer token-de-sessao",
        "content-type": "application/json",
        "cf-connecting-ip": "203.0.113.7",
        "x-forwarded-for": "192.0.2.99",
        ...extra,
      },
      body: JSON.stringify({ hash, texto: text, aparelho: "ignorado", usuario: "ignorado" }),
    }));
  }
  return { request, tokens, reservations, generations: () => generations };
}

Deno.test("exige a chave pública e valida o JWT antes de devolver o cache", async () => {
  const { request, tokens, reservations } = fixtures({ cached: { resultado: result } });
  assert.equal((await request({ apikey: "outra" })).status, 401);
  assert.equal((await request({ authorization: "" })).status, 401);
  assert.equal((await request({ authorization: "Bearer expirado" })).status, 401);
  const response = await request();
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), result);
  assert.deepEqual(tokens, ["expirado", "token-de-sessao"]);
  assert.deepEqual(reservations, []);
});

Deno.test("reserva por identidade confirmada e IP da borda antes de chamar a IA", async () => {
  const { request, reservations, generations } = fixtures();
  for (const ip of ["", "203.0.113.7, 192.0.2.99"]) {
    assert.deepEqual(await (await request({ "cf-connecting-ip": ip })).json(), { erro: "rede" });
  }
  const answer = await (await request()).json();
  assert.equal(answer.cargos[0].nome, "Analista");
  assert.deepEqual(reservations, [{
    name: "reservar_leitura", args: { p_usuario: userId, p_ip: "203.0.113.7", p_teto: 200 },
  }]);
  assert.equal(generations(), 1);
});

Deno.test("não chama a IA quando a reserva é recusada", async () => {
  for (const quota of ["limite", "cota"]) {
    const { request, generations } = fixtures({ quota });
    assert.deepEqual(await (await request()).json(), { erro: quota });
    assert.equal(generations(), 0);
  }
});
