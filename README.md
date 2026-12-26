# Almail AI

A simple AI chatbot. Live at **https://almailgroup.github.io/Almail-AI/**.

> **Status:** live, with answers from Google's Gemini. If the Worker is ever
> missing, the site shows sample replies and says so.

## What's in here

```
frontend/          The app. All editing happens here.
  src/
    api/           Talks to the backend
    components/    What you see on screen
    store/         Chats, unsent messages, settings and toasts
    lib/           Small helpers: files, speech, math, versions, backup
    i18n/          Every word on screen, in English and Arabic
    styles/        Colours, layout, chat and reply styling
  public/          Icons and the install manifest
  scripts/         Copies the build to the repository root
  tests/           Browser tests, run on desktop and phone sizes

backend/
  worker.js        The Cloudflare Worker that asks Gemini for answers
  worker.test.mjs  Its tests

index.html         Built site, served by GitHub Pages. Don't edit by hand.
assets/            Built site, served by GitHub Pages. Don't edit by hand.
```

GitHub Pages serves the root of `main`, which is why the built files sit there.

## Working on it

You need Node 22 or newer.

```bash
cd frontend
npm install
npm run dev        # run it locally, reloads as you edit
npm test           # run the browser tests
npm run deploy     # build and copy the site to the repository root
```

For the backend, run `node --test` inside `backend/`.

After `npm run deploy`, commit and push to `main` to publish.

## Features

- Replies appear as they're written, with stop, try again, copy and read aloud
- A reply cut short by a refresh or a lost connection is kept, with a Continue button
- Editing a message or trying again keeps the old version: `‹ 2/3 ›`
- Images, PDFs, Word, Excel, PowerPoint and text files, by button, paste, or
  dropping them anywhere on the page
- Copied replies paste into Word, Outlook and Excel with real tables
- Voice typing in English, Arabic or the browser's language, where supported
- Searches the web when a question needs it, with links to the pages it used
- Think longer, for harder questions, which can also calculate exact answers
- Chats you can search, pin, rename, download and delete, with undo
- Temporary chats that are never saved
- Back up and restore every chat
- English and Arabic, with the layout mirrored for Arabic
- Slow animated backgrounds: Aurora (the default), Waves, Stars or none
- Dark and light themes, and instructions that apply to every chat
- Works on phones and can be installed to the home screen

Shortcuts: `Ctrl/⌘ K` searches chats, `Ctrl/⌘ Shift O` starts a new chat, `Esc`
stops a reply.

Chats are saved in the visitor's own browser and kept in step between tabs.
There are no accounts yet.

## Installing the backend

1. In the Cloudflare dashboard, open **Workers & Pages**, then the `almail-ai`
   Worker, then **Edit code**.
2. Replace everything there with the contents of
   [`backend/worker.js`](backend/worker.js), and press **Deploy**.
3. Under **Settings › Variables and Secrets**, check there's a secret named
   `GEMINI_API_KEY`. Get a key from [Google AI Studio](https://aistudio.google.com/apikey).
   Never put it in this repository, which is public.
4. To search the whole web, get a free key from [Tavily](https://app.tavily.com)
   (1,000 searches a month, no card) and add it as a secret named
   `TAVILY_API_KEY`. Without it, or once the month's searches are used up, only
   Wikipedia is searched.
5. For exact limits, create a D1 database under **Storage & Databases** and add
   it to the Worker under **Bindings**, with the variable name `DB`. The Worker
   sets up its own table. Without it the limits are only approximate.
6. To check that it's the latest version, open the Worker's address in a
   browser. It should say `"version":8`, and `"search":"web"` if the
   Tavily key is in place.

If `worker.js` changes, repeat steps 1 and 2. The site works with older versions
while you do. The iPhone app needs version 2 or later.

The site checks for the Worker each time it opens, so real answers start as soon
as it's installed. If you use another Worker address, set it in
[`frontend/src/api/chat.ts`](frontend/src/api/chat.ts) and publish again.

The models, the limits and the allowed sites are in `SETTINGS` at the top of
`worker.js`. The limits start at 8 messages a minute and 60 a day for each
person, 200 a day for each internet address, which an office may share, and 500
a day for everyone.

To see why a reply was slow or failed, open the Worker's **Logs** in Cloudflare.
Each try is listed with its model, its time and how it ended. If a model says
nothing for 8 seconds, or stalls half way, the next one is asked as well, and
the first to answer is used. The slower one is listed as `overtaken`. What
people write is never logged.

Worth knowing:

- The Worker only answers this site, but someone determined can imitate it. The
  limits are what protect the key. Sign-in would be stronger.
- On Gemini's free tier, Google may use messages to improve its products and
  people may review them. The words of a web search go to Tavily or Wikipedia.
  Settings tells visitors this.
- Google's terms need the paid tier for visitors in the EEA, UK or Switzerland,
  and say the API is for adults and for professional or business use.

## How the two halves talk

The site sends `POST` with `{ messages, instructions, think }`. Each message has
a `role`, `text` and `files`. An `X-Visitor` header holds a random number for
that browser, so people who share a connection are counted apart. The Worker
answers with one JSON object per line:

| Line | Meaning |
| :-- | :-- |
| `{"type":"start","left":59}` | It's working on it, and how many messages are left today |
| `{"type":"status","state":"…"}` | What it's doing: `waiting`, `thinking`, `searching` or `calculating` |
| `{"type":"text","text":"…"}` | The next piece of the reply, in Markdown |
| `{"type":"done","model":"…"}` | The reply is complete, and which model wrote it |
| `{"type":"error","code":"…"}` | It couldn't finish |

If it refuses straight away, it answers with an error status and
`{"error":"…"}`, with `"retryAfter"` in seconds if it's a limit. The codes, and
the words shown for each, are under `problems` in `frontend/src/i18n/en.ts`.
