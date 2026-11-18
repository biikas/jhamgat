const fs = require('fs');
const { launch, linkIn, screencast } = require('./common');
(async () => {
    const { browser, ctx } = await launch();
  const page = await ctx.newPage();
  const rec = await screencast(page, 'vid');
  const t0 = Date.now();
  const marks = [];
  const mark = async (name) => { marks.push([name, Date.now() / 1000]); };
  const wait = (ms) => page.waitForTimeout(ms);
  const click = async (x, y) => { await page.mouse.move(x, y, { steps: 12 }); await wait(150); await page.mouse.click(x, y); };
  await linkIn(page, { holdQr: 4500 }).catch((e) => console.error(e));
  await mark('linked');
  await wait(9000); await mark('feed');
  await page.mouse.move(800, 600); await wait(800);
  for (let i = 0; i < 6; i++) { await page.mouse.wheel(0, 120); await wait(250); }
  await wait(1200);
  for (let i = 0; i < 6; i++) { await page.mouse.wheel(0, -120); await wait(120); }
  await wait(600);
  await click(80, 190); await wait(1800); await mark('chats');
  await click(390, 210); await wait(2500); await mark('chat');
  await click(1000, 965); await wait(500);
  await page.keyboard.type('Dinner at 7? I will add the bill here', { delay: 65 });
  await wait(400); await page.keyboard.press('Enter'); await wait(2200); await mark('sent');
  await click(1500, 965); await wait(1200); await mark('panel');
  await click(780, 720); await wait(2500); await mark('gifs');
  await click(700, 860); await wait(2800); await mark('gifsent');
  await click(1415, 157); await wait(2600); await mark('money');
  await click(80, 237); await wait(2600); await mark('dashboard');
  await click(80, 284); await wait(2600); await mark('mymoney');
  await click(80, 331); await wait(2600); await mark('activity');
  await rec.stop();
  fs.writeFileSync('marks.json', JSON.stringify(marks, null, 1));
  await ctx.close(); await browser.close();
  console.log(JSON.stringify(marks));
})();
