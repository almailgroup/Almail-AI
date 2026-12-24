import { MessageCircleDashed, PanelLeft, SquarePen } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { Background } from "./components/Background";
import { ChatView } from "./components/ChatView";
import { SettingsDialog } from "./components/SettingsDialog";
import { Sidebar } from "./components/Sidebar";
import { Toast } from "./components/Toast";
import { useText } from "./i18n";
import { useMediaQuery } from "./lib/useMediaQuery";
import { chatInAddress, openChat, setTemporary, useChats } from "./store/chats";
import { useSettings } from "./store/settings";

export function App() {
  const t = useText();
  const ready = useChats((state) => state.ready);
  const activeId = useChats((state) => state.activeId);
  const title = useChats((state) => (state.activeId ? state.chats[state.activeId]?.title : undefined));

  // Either the open chat is temporary, or the next one will be.
  const temporary = useChats((state) => (state.activeId ? Boolean(state.chats[state.activeId]?.temporary) : state.temporary));

  // On a phone the sidebar is a drawer over the chat. It always starts closed,
  // so its state isn't saved the way the desktop one is.
  const phone = useMediaQuery("(max-width: 760px)");
  const [drawerOpen, setDrawerOpen] = useState(false);
  const background = useSettings((state) => state.background);
  const pinnedOpen = useSettings((state) => state.sidebarOpen);
  const setSettings = useSettings((state) => state.set);
  const sidebarOpen = phone ? drawerOpen : pinnedOpen;
  const setSidebarOpen = (open: boolean) => (phone ? setDrawerOpen(open) : setSettings({ sidebarOpen: open }));

  const [settingsOpen, setSettingsOpen] = useState<"top" | "privacy" | null>(null);
  const searchRef = useRef<HTMLInputElement>(null);
  const toggleRef = useRef<HTMLButtonElement>(null);

  const closeDrawer = () => setDrawerOpen(false);
  const newChat = () => {
    openChat(null);
    closeDrawer();
    requestAnimationFrame(() => document.getElementById("message")?.focus());
  };

  useAddressBar(ready, activeId);
  useEffect(() => {
    document.title = title ? `${title} · Almail AI` : "Almail AI";
  }, [title]);

  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if (document.querySelector("dialog[open]")) return;
      const key = event.key.toLowerCase();
      if ((event.metaKey || event.ctrlKey) && key === "k") {
        event.preventDefault();
        setSidebarOpen(true);
        // The sidebar can't take focus until it has been drawn open.
        requestAnimationFrame(() => searchRef.current?.focus());
      } else if ((event.metaKey || event.ctrlKey) && event.shiftKey && key === "o") {
        event.preventDefault();
        newChat();
      } else if (key === "escape" && drawerOpen && !document.querySelector(":popover-open")) {
        closeDrawer();
        toggleRef.current?.focus();
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  });

  return (
    <div className="app" data-sidebar={sidebarOpen ? "open" : "closed"}>
      <Sidebar
        open={sidebarOpen}
        searchRef={searchRef}
        onClose={() => setSidebarOpen(false)}
        onNewChat={newChat}
        onPick={closeDrawer}
        onSettings={() => {
          closeDrawer();
          setSettingsOpen("top");
        }}
      />
      <div className="scrim" onClick={closeDrawer} />

      <main className="main" inert={phone && drawerOpen}>
        {background !== "off" ? <Background scene={background} dim={Boolean(activeId)} /> : null}
        <header className="topbar">
          {!sidebarOpen || phone ? (
            <button ref={toggleRef} className="icon-button" onClick={() => setSidebarOpen(true)} aria-label={t.openSidebar}>
              <PanelLeft className="flips" />
            </button>
          ) : null}
          <h1 className="topbar-title"><span dir="auto">{title}</span></h1>
          {activeId && temporary ? (
            <span className="temporary" title={t.temporaryHint}><MessageCircleDashed />{t.temporary}</span>
          ) : null}
          {!activeId ? (
            <button
              className="icon-button temporary-switch"
              data-on={temporary || undefined}
              aria-pressed={temporary}
              onClick={() => setTemporary(!temporary)}
            >
              <MessageCircleDashed />
              {t.temporary}
            </button>
          ) : null}
          {(!sidebarOpen || phone) && activeId ? (
            <button className="icon-button" onClick={newChat} aria-label={t.newChat}>
              <SquarePen />
            </button>
          ) : null}
        </header>
        {ready ? <ChatView key={activeId ?? "new"} chatId={activeId} onPrivacy={() => setSettingsOpen("privacy")} /> : null}
      </main>

      <SettingsDialog open={settingsOpen} onClose={() => setSettingsOpen(null)} />
      {settingsOpen ? null : <Toast />}
    </div>
  );
}

/** Keeps the open chat in the address bar, so Back and reload do what you'd expect. */
function useAddressBar(ready: boolean, activeId: string | null) {
  useEffect(() => {
    const follow = () => openChat(chatInAddress());
    window.addEventListener("popstate", follow);
    return () => window.removeEventListener("popstate", follow);
  }, []);

  useEffect(() => {
    if (!ready || chatInAddress() === activeId) return;
    history.pushState(null, "", activeId ? `#/chat/${activeId}` : location.pathname + location.search);
  }, [ready, activeId]);
}
