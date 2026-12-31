// Klicktest: abmelden und wieder anmelden, gegen ein nachgebautes Home Assistant. Aufruf: node tests/login.mjs STARTSEITE
import { createRequire } from "node:module"; import { spawn } from "node:child_process";
const { chromium } = createRequire("/opt/npm-tools/node_modules/")("playwright");
const s = spawn("python3", ["tests/login_demo.py"], { env: { ...process.env, RPOS_START: process.argv[2] }, stdio: ["ignore", "pipe", "inherit"] }); const [key, sess] = String(await new Promise((r) => s.stdout.once("data", r))).trim().split(" "); await new Promise((r) => setTimeout(r, 1500));
const b = await chromium.launch({ executablePath: "/usr/bin/google-chrome" }), c = await b.newContext({ viewport: { width: 1536, height: 960 } }); let ok = true; const is = (t, v) => { ok &&= !!v; console.log(v ? "ok  " : "FEHL", t); };
const me = (p) => p.evaluate(async () => (await (await fetch("/x/me")).json()).in);
try { await c.addCookies([{ name: "rpos", value: key, domain: "localhost", path: "/", httpOnly: true, sameSite: "Strict" }, { name: "rps", value: sess, domain: "localhost", path: "/", httpOnly: true, sameSite: "Lax" }]);
  const p = await c.newPage(); p.setDefaultTimeout(12000); const konto = async () => { await p.waitForTimeout(1500); await p.evaluate(async () => (await import("/js/shell.js")).open("settings")); await p.waitForTimeout(900); await p.locator(".win >> text=Konto").first().click(); await p.waitForTimeout(500); };
  await p.goto("http://localhost:8790/"); await p.waitForSelector("#dock button"); is("am Anfang angemeldet", await me(p));
  await konto(); await p.click("[data-a=sout]"); await p.click('dialog button[value="ok"]'); await p.waitForTimeout(2500); is("abgemeldet", !(await me(p))); is("Laptop bleibt nutzbar", await p.locator("#login").isHidden());
  await konto(); await p.click(".win [data-a=login]"); await p.waitForSelector("#login form"); is("Anmeldebildschirm kommt", 1); await p.waitForTimeout(900);
  if (await p.locator("#login input[name=username]").isVisible()) await p.fill("#login input[name=username]", "max"); await p.fill("#login input[name=password]", "falsch"); await p.click("#login .lb"); await p.waitForSelector("text=stimmt nicht"); is("falsches Passwort erklärt", 1);
  await p.fill("#login input[name=username]", "max"); await p.fill("#login input[name=password]", "richtig"); await p.click("#login .lb"); await p.waitForTimeout(2500); is("wieder angemeldet", await me(p)); is("Anmeldebildschirm weg", await p.locator("#login").isHidden());
  await p.evaluate(() => fetch("/auth/logout", { method: "POST" })); await p.goto("http://localhost:8790/"); await p.waitForTimeout(2500);
  await p.click("#dock [data-go=apps]"); await p.waitForSelector("#osq"); is("Apps zeigt ohne Server die Programme des Laptops", 1);
  await p.waitForTimeout(900); await p.click("#dock [data-go=house]"); await p.waitForSelector("text=Für Zuhause anmelden?"); if (process.argv[3]) await p.screenshot({ path: process.argv[3] }); await p.click('dialog button[value="ok"]'); await p.waitForSelector("#login form"); is("Zuhause bietet die Anmeldung an", 1); await p.waitForTimeout(900);
  if (await p.locator("#login input[name=username]").isVisible()) await p.fill("#login input[name=username]", "max"); await p.fill("#login input[name=password]", "richtig"); await p.click("#login .lb"); await p.waitForSelector(".v-house", { timeout: 9000 }); is("danach öffnet sich Zuhause", 1);
} catch (e) { is(e.message.split("\n")[0], 0); } finally { await b.close(); s.kill(); } process.exit(ok ? 0 : 1);
