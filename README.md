# Almail AI

A simple AI chatbot. Live at **https://almailgroup.github.io/Almail-AI/**.

> **Status:** the front end is finished. The backend hasn't been built yet, so
> replies on the site are samples, and the page says so.

## What's in here

```
frontend/          The app. All editing happens here.
  src/
    api/           Where the backend plugs in
    components/    What you see on screen
    store/         Chats, settings and toasts
    lib/           Small helpers: files, speech, math, search
    styles/        Colours, layout, chat and reply styling
  public/          Icons and the install manifest
  scripts/         Copies the build to the repository root
  tests/           Browser tests, run on desktop and phone sizes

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

After `npm run deploy`, commit and push to `main` to publish.

## Features

- Replies appear as they're written, with stop, try again, copy and read aloud
- Edit a message and get a new answer from that point
- Images, PDFs and text files by button, drag and drop, or paste
- Voice typing, in browsers that support it
- Tools for a message: search the web, think longer, create an image
- Chats you can search, pin, rename, download and delete, with undo
- Formatted replies: tables, lists, highlighted code and math
- Slow animated backgrounds: Aurora (the default), Waves, Stars or none
- Dark and light themes, and instructions that apply to every chat
- Works on phones and can be installed to the home screen

Shortcuts: `Ctrl/⌘ K` searches chats, `Ctrl/⌘ Shift O` starts a new chat, `Esc`
stops a reply.

Chats are saved in the visitor's own browser. There are no accounts yet.

## Connecting a backend

Everything goes through one function, `streamReply`, in
[`frontend/src/api/chat.ts`](frontend/src/api/chat.ts). It receives the
conversation, the user's instructions, the tools they switched on and a signal
for Stop, and it returns pieces of Markdown. Replace the preview function with
one that calls the real service, set `isPreview` to `false`, and the rest of
the app works as it is.

Two rules for whoever builds it:

- The AI provider's key stays on the server. This repository and everything in
  the built site are public.
- The server has to check who is calling and limit how much they can use. A
  password shipped in the front end protects nothing, since anyone can read it.
