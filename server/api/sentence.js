// GET /api/sentence?word=gossamer&pos=noun&sense=Anything%20delicate%2C%20light%20and%20flimsy.
// → { "sentence": "…" }
// The app's last resort for "Use it in a sentence", when the phone has no on-device model and the
// dictionary has no example. Only the word, its part of speech and the dictionary's sense are sent:
// nothing about the person. Answers are cached at Vercel's edge per URL, so each word costs once.
import Anthropic from "@anthropic-ai/sdk";

const client = new Anthropic(); // ANTHROPIC_API_KEY, set in the Vercel project's environment
const MODEL = "claude-haiku-5-5";
const POS = new Set(["noun", "verb", "adjective", "adverb"]);

export async function GET(request) {
  const q = new URL(request.url).searchParams;
  const word = (q.get("word") ?? "").trim().toLowerCase();
  const pos = POS.has(q.get("pos")) ? q.get("pos") : "";
  const sense = (q.get("sense") ?? "").trim().slice(0, 300);
  if (!/^[a-z][a-z'-]{0,39}$/.test(word)) return json({ error: "bad word" }, 400);

  try {
    const msg = await client.messages.create({
      model: MODEL,
      max_tokens: 1024,
      output_config: { effort: "low" },
      system: "You write example sentences for a dictionary app read by teens and adults. Plain, modern, natural English. No markdown, no quotes, no preamble.",
      messages: [{
        role: "user",
        content: `Write one natural example sentence (8 to 25 words) that uses the word "${word}"` +
          (pos ? ` as a ${pos}` : "") + (sense ? `, in this sense: ${sense}` : "") +
          ". The sentence should make the meaning clear from context. Reply with only the sentence.",
      }],
    });
    if (msg.stop_reason === "refusal") return json({ error: "declined" }, 422);
    const sentence = msg.content.filter((b) => b.type === "text").map((b) => b.text).join("").trim().replace(/^["“]|["”]$/g, "");
    if (!sentence.toLowerCase().includes(word.slice(0, Math.max(4, word.length - 2)))) return json({ error: "missed the word" }, 502);
    return json({ sentence }, 200, "public, s-maxage=31536000, stale-while-revalidate=86400");
  } catch (e) {
    console.error(e);
    return json({ error: "unavailable" }, e instanceof Anthropic.RateLimitError ? 429 : 503);
  }
}

function json(body, status, cache = "no-store") {
  return Response.json(body, { status, headers: { "Cache-Control": cache } });
}
