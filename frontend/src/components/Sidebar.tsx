import { Download, Ellipsis, PanelLeft, Pencil, Pin, PinOff, Search, Settings, SquarePen, Trash2, X } from "lucide-react";
import { type RefObject, useMemo, useState } from "react";
import { useText } from "../i18n";
import { findIn, groupChats, type Match, toMarkdown } from "../lib/chats";
import { download } from "../lib/files";
import type { Chat } from "../lib/types";
import { deleteChat, openChat, updateChat, useChats } from "../store/chats";
import { Menu } from "./Menu";
import { Wordmark } from "./Wordmark";

interface SidebarProps {
  open: boolean;
  searchRef: RefObject<HTMLInputElement | null>;
  onClose: () => void;
  onNewChat: () => void;
  onPick: () => void;
  onSettings: () => void;
}

export function Sidebar({ open, searchRef, onClose, onNewChat, onPick, onSettings }: SidebarProps) {
  const chats = useChats((state) => state.chats);
  const activeId = useChats((state) => state.activeId);
  const t = useText();
  const [query, setQuery] = useState("");
  const searching = Boolean(query.trim());

  const { groups, matches } = useMemo(() => {
    const matches = new Map<string, Match>();
    const listed = Object.values(chats).filter((chat) => {
      if (chat.temporary) return false;
      const match = searching ? findIn(chat, query) : {};
      if (match) matches.set(chat.id, match);
      return match;
    });
    return { groups: groupChats(listed), matches };
  }, [chats, query, searching]);

  return (
    <aside className="sidebar" inert={!open} aria-label={t.chats}>
      <div className="sidebar-inner">
        <div className="sidebar-head">
          <Wordmark className="wordmark" />
          <button className="icon-button" onClick={onClose} aria-label={t.closeSidebar}>
            <PanelLeft className="flips" />
          </button>
        </div>

        <button className="nav-row" onClick={onNewChat}>
          <SquarePen />
          {t.newChat}
        </button>
        <div className="nav-row search">
          <Search />
          <input
            ref={searchRef}
            value={query}
            onChange={(event) => setQuery(event.target.value)}
            onKeyDown={(event) => {
              if (event.key === "Escape" && query) {
                event.stopPropagation();
                setQuery("");
              }
            }}
            placeholder={t.searchChats}
            aria-label={t.searchChats}
          />
          {query ? (
            <button className="icon-button small" onClick={() => setQuery("")} aria-label={t.clearSearch}>
              <X />
            </button>
          ) : null}
        </div>

        <nav className="chat-list" aria-label={t.yourChats}>
          {groups.map((group) => (
            <section key={group.name}>
              <h2>{t.groups[group.name]}</h2>
              <ul>
                {group.chats.map((chat) => (
                  <ChatRow
                    key={chat.id}
                    chat={chat}
                    active={chat.id === activeId}
                    snippet={matches.get(chat.id)?.snippet}
                    onOpen={() => {
                      const messageId = matches.get(chat.id)?.messageId;
                      openChat(chat.id, messageId ? { messageId, query } : null);
                      onPick();
                    }}
                  />
                ))}
              </ul>
            </section>
          ))}
          {!groups.length ? (
            <p className="chat-list-empty">{searching ? t.noMatches : t.noChats}</p>
          ) : null}
        </nav>

        <button className="nav-row" onClick={onSettings}>
          <Settings />
          {t.settings}
        </button>
      </div>
    </aside>
  );
}

interface ChatRowProps {
  chat: Chat;
  active: boolean;
  /** The words around a search match. */
  snippet?: string;
  onOpen: () => void;
}

function ChatRow({ chat, active, snippet, onOpen }: ChatRowProps) {
  const t = useText();
  const [renaming, setRenaming] = useState(false);

  if (renaming) {
    const finish = (title: string) => {
      if (title.trim()) updateChat(chat.id, { title: title.trim() });
      setRenaming(false);
    };
    return (
      <li className="chat-row" data-active>
        <input
          className="rename"
          defaultValue={chat.title}
          aria-label={t.chatName}
          autoFocus
          onFocus={(event) => event.target.select()}
          onBlur={(event) => finish(event.target.value)}
          onKeyDown={(event) => {
            if (event.nativeEvent.isComposing) return;
            if (event.key === "Enter") finish(event.currentTarget.value);
            if (event.key === "Escape") {
              event.stopPropagation();
              setRenaming(false);
            }
          }}
        />
      </li>
    );
  }

  return (
    <li className="chat-row" data-active={active || undefined} data-found={snippet ? true : undefined}>
      <button className="chat-link" onClick={onOpen} aria-current={active ? "page" : undefined}>
        <span dir="auto">{chat.title}</span>
        {snippet ? <small dir="auto">{snippet}</small> : null}
      </button>
      <Menu
        label={t.optionsFor(chat.title)}
        trigger={<Ellipsis />}
        className="icon-button small"
        items={[
          { label: t.rename, icon: Pencil, run: () => setRenaming(true) },
          { label: chat.pinned ? t.unpin : t.pin, icon: chat.pinned ? PinOff : Pin, run: () => updateChat(chat.id, { pinned: !chat.pinned }) },
          { label: t.download, icon: Download, run: () => download(`${chat.title.replace(/[\\/:*?"<>|…]/g, "").trim() || "chat"}.md`, toMarkdown(chat)) },
          { label: t.delete, icon: Trash2, danger: true, run: () => deleteChat(chat.id) },
        ]}
      />
    </li>
  );
}
