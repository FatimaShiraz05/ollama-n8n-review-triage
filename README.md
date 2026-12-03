# Ollama + n8n: Customer Review Triage

**🔴 Live demo: [fatimashiraz05.github.io/ollama-n8n-review-triage](https://fatimashiraz05.github.io/ollama-n8n-review-triage/)** (recorded AI answers, and the urgency rules running live in your browser)

![Live demo page](screenshots/demo.png)

An n8n workflow that reads a customer review, sends it to a **local AI model (Gemma 3 1B via Ollama)** and returns a ready-to-use answer: sentiment, category, whether it is urgent, a one-line summary and a polite reply draft.

Everything runs **on a normal laptop, on the CPU**. No GPU, no cloud API key and no per-message cost, and customer data never leaves the machine.

```
POST /webhook/review-triage          n8n                                 Ollama (local)
{"text": "Order late, box damaged"} -> Prepare Prompt -> Ask Ollama ----> gemma3:1b
                                     <- Send Result  <- Parse Answer <---- JSON answer
```

Real answer from the test run on 3 December 2026:

```json
{
  "review": "Order 5 din late aaya aur box damaged tha. Refund chahiye!",
  "sentiment": "negative",
  "category": "delivery",
  "urgent": true,
  "urgent_reason": "refund",
  "summary": "The order was late and the box arrived damaged, understandably, and the customer is requesting a refund.",
  "reply": "We sincerely apologize for the delay and damaged box. We’re looking into this immediately to ensure a better experience for you.",
  "model": "gemma3:1b",
  "seconds": 14.1
}
```

## Test results

Six made-up reviews, sent through n8n and `gemma3:1b` on a Dell Inspiron 15 (Intel i5-1235U, 8 GB RAM, no graphics card):

| | Result |
|---|---|
| Urgent flag correct (decided by rules) | 6 of 6 |
| Sentiment correct (decided by the AI model) | 6 of 6 |
| Time per review | 10.8 to 14.1 seconds |

All six answers are in [`demo/results.json`](demo/results.json), exactly as the model wrote them.

**What the first test taught me:** at first the model also decided what was urgent, and it marked "Price thori zyada hai lekin product theek hai" (a bit expensive, but fine) as negative and urgent. Urgency is now decided by plain rules in **Parse Answer**, and the prompt explains mixed reviews. That review is now neutral and not urgent.

**Limits:** six reviews are a small test, and I wrote the rules with reviews like these in mind. A 1B model makes mistakes, and the rules only know the words in their list. Test with your own reviews, and let a person check each reply before it is sent.

## How it works

| Node | What it does |
|---|---|
| **Review Webhook** | Receives `POST {"text": "..."}` at `/webhook/review-triage` |
| **Prepare Prompt** | Checks the text and builds the prompt plus a JSON schema, so the model must answer in a fixed shape |
| **Ask Ollama** | Calls `http://127.0.0.1:11434/api/generate` with `temperature: 0` (stable answers) and a 3-minute timeout for slow CPUs |
| **Parse Answer** | Turns the model output into clean fields and falls back to safe values if the model returns something unexpected. Decides `urgent` with word rules (refund, damaged, lost, wrong item...), not with the AI |
| **Send Result** | Returns the JSON to the caller |

Categories: `delivery`, `product_quality`, `price`, `customer_service`, `other`. Works with English and Roman Urdu reviews.

## Run it on Windows

You need Ollama installed. `setup/laptop-setup.ps1` installs it, together with Python, Git, VS Code, uv and FFmpeg.

**1. Start n8n.** In PowerShell, inside this folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\start-n8n.ps1
```

On the first run this downloads its own copy of Node.js 24 into `%USERPROFILE%\.node24`, installs n8n there, downloads `gemma3:1b` (about 800 MB), imports and publishes the workflow, then starts n8n at http://localhost:5678. Keep this window open.

The n8n install is big: it took 42 minutes on the 8 GB test laptop, and the first start took about 5 minutes. Node.js 24 is used because n8n 2.49.9 does not install on Node.js 26 without extra build tools.

**2. Test it.** Open a second PowerShell window in the same folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\test-workflow.ps1
```

It waits until n8n is ready, sends six sample reviews, and prints the answers and how many were correct. On the test laptop each review took 10 to 15 seconds.

Call it from anything else (a website form, Shopify or WhatsApp automation, Google Sheets) with a plain HTTP request:

```powershell
Invoke-RestMethod http://localhost:5678/webhook/review-triage -Method Post -ContentType 'application/json' -Body '{"text":"Delivery bohat fast thi, shukriya!"}'
```

To use a bigger model (for example `gemma3:4b` on a 16 GB machine), send `"model": "gemma3:4b"` in the request body or change the default in the **Prepare Prompt** node.

## Testing without a model

`tests/test_rules.js` checks the urgency rules inside the workflow file. It needs only Node.js:

```bash
node tests/test_rules.js
```

`tests/mock_ollama.py` is a small fake Ollama server that returns a fixed, valid answer. It lets you test the n8n side on any machine. Stop the real Ollama first, because both use port 11434:

```bash
python tests/mock_ollama.py
```

## Adapting it

The same pattern of webhook, local LLM and structured JSON fits support-ticket routing, lead qualification, invoice or email data extraction, and product description writing. Usually only the prompt and the JSON schema in **Prepare Prompt** need to change.

**Tech:** n8n 2.49, Ollama, Gemma 3 (1B), PowerShell, Python (mock server).
