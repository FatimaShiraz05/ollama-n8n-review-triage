# test-workflow.ps1 - sends sample reviews to the running n8n workflow and checks the answers.
# Start n8n first (start-n8n.ps1), then run this in a second PowerShell window:
#   powershell -ExecutionPolicy Bypass -File .\test-workflow.ps1

# Add  -Save demo\results.json  to store the answers for the demo page.
param([string]$Save)

$url = 'http://127.0.0.1:5678/webhook/review-triage'
$cases = @(
    @{ text = 'Order 5 din late aaya aur box damaged tha. Refund chahiye!';      sentiment = 'negative'; urgent = $true  }
    @{ text = 'Great quality shirt, fitting bhi perfect hai. Will order again.'; sentiment = 'positive'; urgent = $false }
    @{ text = 'Price thori zyada hai lekin product theek hai.';                  sentiment = 'neutral';  urgent = $false }
    @{ text = 'Parcel abhi tak nahi mila, 2 hafte ho gaye.';                     sentiment = 'negative'; urgent = $true  }
    @{ text = 'I received the wrong size. Please exchange it.';                  sentiment = 'negative'; urgent = $true  }
    @{ text = 'Fast delivery and the staff were very helpful.';                  sentiment = 'positive'; urgent = $false }
)

# n8n answers 404 until its webhooks are ready, so wait for the first real answer
Write-Host 'Waiting for the workflow to be ready...'
$ready = $false
for ($i = 0; $i -lt 180 -and -not $ready; $i++) {
    try {
        Invoke-RestMethod $url -Method Post -Body '{"text":"Good product."}' -ContentType 'application/json' -TimeoutSec 300 | Out-Null
        $ready = $true
    } catch { Start-Sleep 5 }
}
if (-not $ready) { Write-Host 'The workflow did not answer. Is start-n8n.ps1 running?' -ForegroundColor Red; exit 1 }

$results = foreach ($case in $cases) {
    Write-Host "Sending: $($case.text)"
    $body = @{ text = $case.text } | ConvertTo-Json
    try {
        $r = Invoke-RestMethod -Uri $url -Method Post -Body $body -ContentType 'application/json; charset=utf-8' -TimeoutSec 300
        [pscustomobject]@{
            review       = $r.review
            sentiment    = $r.sentiment
            sentiment_ok = ($r.sentiment -eq $case.sentiment)
            category     = $r.category
            urgent       = $r.urgent
            urgent_ok    = ($r.urgent -eq $case.urgent)
            reason       = $r.urgent_reason
            seconds      = $r.seconds
            summary      = $r.summary
            reply        = $r.reply
        }
    } catch {
        Write-Host "  Failed: $($_.Exception.Message)" -ForegroundColor Red
    }
}

$results | Format-List
if ($Save) {
    $path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Save)
    $json = @{ model = 'gemma3:1b'; date = (Get-Date -Format 'yyyy-MM-dd'); results = @($results) } | ConvertTo-Json -Depth 5
    [IO.File]::WriteAllText($path, $json)   # UTF-8 without BOM
    Write-Host "Saved -> $path"
}
$n = $cases.Count
Write-Host "Answered:          $(@($results).Count) of $n"
Write-Host "Urgent correct:    $(@($results | Where-Object urgent_ok).Count) of $n   (decided by rules)"
Write-Host "Sentiment correct: $(@($results | Where-Object sentiment_ok).Count) of $n   (decided by the AI model)"
