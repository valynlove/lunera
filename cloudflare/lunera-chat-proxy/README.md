# Lunera Chat Proxy (Cloudflare Worker)

Zero-dependency Cloudflare Worker that proxies streaming Moonlight Chat requests from Lunera to the Gemini Developer API while verifying Firebase Auth ID tokens (`mylittleproject1-54cc5`).

## Quick Setup via Cloudflare Dashboard (~3 minutes)

1. Sign in to [Cloudflare Dashboard](https://dash.cloudflare.com/) → **Workers & Pages** → **Create** → **Create Worker**.
2. Name it `lunera-chat-proxy` and click **Deploy**.
3. Click **Edit code**, replace the default script with the contents of `worker.js`, and click **Deploy**.
4. Open **Settings → Variables and Secrets** → **Add**:
   - Type: **Secret**
   - Variable name: `GEMINI_API_KEY`
   - Value: your Google AI Studio API key (`AIza...`)
   - Click **Deploy**.
5. *(Optional)* Verify by opening `https://lunera-chat-proxy.<your-subdomain>.workers.dev/health` in a browser — you should see `{"ok":true,"service":"lunera-chat-proxy","configured":true}`.
6. In **Firebase Console → Remote Config**, add parameter:
   - Key: `companion_ai_proxy_url`
   - Value: `https://lunera-chat-proxy.<your-subdomain>.workers.dev`
   - Click **Publish changes**.

## CLI Deploy Alternative

```bash
cd cloudflare/lunera-chat-proxy
npx wrangler login
npx wrangler secret put GEMINI_API_KEY
npx wrangler deploy
```
