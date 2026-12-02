// Tests the urgency rules inside the workflow file. Needs only Node.js (no n8n, no AI model).
// Run:  node tests/test_rules.js
const fs = require('fs');
const path = require('path');

const file = path.join(__dirname, '..', 'workflows', 'review-triage.json');
const workflow = JSON.parse(fs.readFileSync(file, 'utf8'));
const code = workflow.nodes.find((n) => n.name === 'Parse Answer').parameters.jsCode;
const run = new Function('$json', '$', code);

function parse(review, aiAnswer) {
  const response = typeof aiAnswer === 'string' ? aiAnswer : JSON.stringify(aiAnswer);
  const prepared = { item: { json: { text: review, ollamaRequest: { model: 'test' } } } };
  return run({ response }, () => prepared).json;
}

// [review, sentiment the AI returned, expected urgent]
const cases = [
  ['Order 5 din late aaya aur box damaged tha. Refund chahiye!', 'negative', true],
  ['Great quality shirt, fitting bhi perfect hai. Will order again.', 'positive', false],
  ['Price thori zyada hai lekin product theek hai.', 'negative', false], // the AI called this urgent
  ['Parcel abhi tak nahi mila, 2 hafte ho gaye.', 'negative', true],
  ['I received the wrong size.', 'neutral', true],
  ['Paise wapas karo, yeh dhoka hai', 'negative', true],
  ['Packing was simple but not damaged, delivery was slow.', 'neutral', false],
  ['Refund was quick, great service!', 'positive', false],
  ['Delivery was a bit slow.', 'negative', false],
];

let failed = 0;
for (const [review, sentiment, expected] of cases) {
  const got = parse(review, { sentiment, category: 'other', urgent: !expected, summary: 's', reply: 'r' });
  const ok = got.urgent === expected;
  if (!ok) failed += 1;
  console.log(`${ok ? 'PASS' : 'FAIL'}  urgent=${got.urgent} (${got.urgent_reason})  ${review}`);
}

// A broken AI answer must not hide an urgent review
const broken = parse('Box damaged tha, refund chahiye', 'not json at all');
const ok = broken.urgent === true && broken.sentiment === 'neutral' && broken.category === 'other';
if (!ok) failed += 1;
console.log(`${ok ? 'PASS' : 'FAIL'}  unreadable AI answer still gives urgent=true`);

console.log(failed ? `${failed} TEST(S) FAILED` : 'ALL TESTS PASSED');
process.exit(failed ? 1 : 0);
