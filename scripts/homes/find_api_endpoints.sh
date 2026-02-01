#!/bin/bash
# Download the main JS bundle
curl -s "https://housesigma.com/assets/index.2a242f42.js" \
  -H "user-agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36" \
  > /tmp/hs_bundle.js
echo "Bundle size: $(wc -c < /tmp/hs_bundle.js) bytes"
echo "---"

# Search for API path patterns
echo "=== API paths ==="
grep -oP '"/[a-z]+/api/[^"]+"|'"'"'/[a-z]+/api/[^'"'"']+'"'"'' /tmp/hs_bundle.js | sort -u | head -40

echo ""
echo "=== login paths ==="
grep -oP '"[^"]*login[^"]*"' /tmp/hs_bundle.js | grep -i 'api\|member\|auth' | sort -u | head -20

echo ""
echo "=== listing endpoints ==="
grep -oP '"[^"]*listing/[^"]*"' /tmp/hs_bundle.js | sort -u | head -30

echo ""
echo "=== soldlisting ==="
grep -oP '"[^"]*sold[^"]*list[^"]*"' /tmp/hs_bundle.js | sort -u | head -20

echo ""
echo "=== search endpoints ==="
grep -oP '"[^"]*search[^"]*"' /tmp/hs_bundle.js | grep -i 'api\|list\|property' | sort -u | head -20

echo ""
echo "=== bk patterns ==="
grep -oP '"[^"]*bk[a-z0-9]*[^"]*api[^"]*"' /tmp/hs_bundle.js | sort -u | head -20
