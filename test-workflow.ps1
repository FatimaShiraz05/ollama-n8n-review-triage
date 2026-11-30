# test-workflow.ps1 - sends sample reviews to the running n8n workflow.
# Start n8n first (start-n8n.ps1), then run this in a second PowerShell window:
#   powershell -ExecutionPolicy Bypass -File .\test-workflow.ps1

$url = 'http://localhost:5678/webhook/review-triage'
$reviews = @(
    'Order 5 din late aaya aur box damaged tha. Refund chahiye!',
    'Great quality shirt, fitting bhi perfect hai. Will order again.',
    'Price thori zyada hai lekin product theek hai.'
)

$results = foreach ($text in $reviews) {
    Write-Host "Sending: $text"
    $body = @{ text = $text } | ConvertTo-Json
    try {
        Invoke-RestMethod -Uri $url -Method Post -Body $body -ContentType 'application/json; charset=utf-8' -TimeoutSec 300
    } catch {
        Write-Host "  Failed: $($_.Exception.Message)" -ForegroundColor Red
    }
}

$results | Format-Table sentiment, category, urgent, seconds, reply -AutoSize -Wrap
