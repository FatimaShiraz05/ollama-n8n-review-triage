# Ollama + n8n: Customer Review Triage

An n8n workflow that reads a customer review, sends it to a **local AI model (Gemma 3 1B via Ollama)** and returns a ready-to-use answer: sentiment, category, whether it is urgent, a one-line summary and a polite reply draft.

Everything runs **on a normal laptop, on the CPU**. No GPU, no cloud API key and no per-message cost, and customer data never leaves the machine.

```
POST /webhook/review-triage          n8n                                 Ollama (local)
{"text": "Order late, box damaged"} -> Prepare Prompt -> Ask Ollama ----> gemma3:1b
                                     <- Send Result  <- Parse Answer <---- JSON answer
```

Example answer (illustrative; the exact wording depends on the model):

```json
{
  "review": "Order 5 din late aaya aur box damaged tha. Refund chahiye!",
  "sentiment": "negative",
  "category": "delivery",
  "urgent": true,
  "summary": "Customer received a late, damaged order and wants a refund.",
  "reply": "We are very sorry about the delay and the damaged box. Our team will contact you today about your refund.",
  "model": "gemma3:1b",
  "seconds": 6.4
}
```

## How it works

| Node | What it does |
|---|---|
| **Review Webhook** | Receives `POST {"text": "..."}` at `/webhook/review-triage` |
| **Prepare Prompt** | Checks the text and builds the prompt plus a JSON schema, so the model must answer in a fixed shape |
| **Ask Ollama** | Calls `http://127.0.0.1:11434/api/generate` with `temperature: 0` (stable answers) and a 3-minute timeout for slow CPUs |
| **Parse Answer** | Turns the model output into clean fields and falls back to safe values if the model returns something unexpected |
| **Send Result** | Returns the JSON to the caller |

Categories: `delivery`, `product_quality`, `price`, `customer_service`, `other`. Works with English and Roman Urdu reviews.

## Run it on Windows

You need Ollama installed. `setup/laptop-setup.ps1` installs it, together with Python, Git, uv, FFmpeg and Node.js.

**1. Start n8n.** In PowerShell, inside this folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\start-n8n.ps1
```

On the first run this installs Node.js and n8n, downloads `gemma3:1b` (about 800 MB), imports and publishes the workflow, then starts n8n at http://localhost:5678. Keep this window open.

**2. Test it.** Open a second PowerShell window in the same folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\test-workflow.ps1
```

It sends three sample reviews and prints a table of the answers. On a laptop CPU, each review takes a few seconds.

Call it from anything else (a website form, Shopify or WhatsApp automation, Google Sheets) with a plain HTTP request:

```powershell
Invoke-RestMethod http://localhost:5678/webhook/review-triage -Method Post -ContentType 'application/json' -Body '{"text":"Delivery bohat fast thi, shukriya!"}'
```

To use a bigger model (for example `gemma3:4b` on a 16 GB machine), send `"model": "gemma3:4b"` in the request body or change the default in the **Prepare Prompt** node.

## Testing without a model

`tests/mock_ollama.py` is a small fake Ollama server that returns a fixed, valid answer. It lets you test the n8n side on any machine. Stop the real Ollama first, because both use port 11434:

```bash
python tests/mock_ollama.py
```

## Adapting it

The same pattern of webhook, local LLM and structured JSON fits support-ticket routing, lead qualification, invoice or email data extraction, and product description writing. Usually only the prompt and the JSON schema in **Prepare Prompt** need to change.

**Tech:** n8n 2.49, Ollama, Gemma 3 (1B), PowerShell, Python (mock server).
