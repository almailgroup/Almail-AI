import { Download, Ellipsis, PanelLeft, Pencil, Pin, PinOff, Search, Settings, SquarePen, Trash2, X } from "lucide-react";
import { type RefObject, useMemo, useState } from "react";
import { groupChats, matches, toMarkdown } from "../lib/chats";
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
  const [query, setQuery] = useState("");

  const groups = useMemo(() => {
    const all = Object.values(chats);
    return groupChats(query.trim() ? all.filter((chat) => matches(chat, query)) : all);
  }, [chats, query]);

  return (
    <aside className="sidebar" inert={!open} aria-label="Chats">
      <div className="sidebar-inner">
        <div className="sidebar-head">
          <Wordmark className="wordmark" />
          <button className="icon-button" onClick={onClose} aria-label="Close sidebar">
            <PanelLeft />
          </button>
        </div>

        <button className="nav-row" onClick={onNewChat}>
          <SquarePen />
          New chat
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
            placeholder="Search chats"
            aria-label="Search chats"
          />
          {query ? (
            <button className="icon-button small" onClick={() => setQuery("")} aria-label="Clear search">
              <X />
            </button>
          ) : null}
        </div>

        <nav className="chat-list" aria-label="Your chats">
          {groups.map((group) => (
            <section key={group.label}>
              <h2>{group.label}</h2>
              <ul>
                {group.chats.map((chat) => (
                  <ChatRow
                    key={chat.id}
                    chat={chat}
                    active={chat.id === activeId}
                    onOpen={() => {
                      openChat(chat.id);
                      onPick();
                    }}
                  />
                ))}
              </ul>
            </section>
          ))}
          {!groups.length ? (
            <p className="chat-list-empty">{query.trim() ? "No chats match your search." : "Your chats will show up here."}</p>
          ) : null}
        </nav>

        <button className="nav-row" onClick={onSettings}>
          <Settings />
          Settings
        </button>
      </div>
    </aside>
  );
}

function ChatRow({ chat, active, onOpen }: { chat: Chat; active: boolean; onOpen: () => void }) {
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
          aria-label="Chat name"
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
    <li className="chat-row" data-active={active || undefined}>
      <button className="chat-link" dir="auto" onClick={onOpen} aria-current={active ? "page" : undefined}>
        {chat.title}
      </button>
      <Menu
        label={`Options for ${chat.title}`}
        trigger={<Ellipsis />}
        className="icon-button small"
        items={[
          { label: "Rename", icon: Pencil, run: () => setRenaming(true) },
          { label: chat.pinned ? "Unpin" : "Pin", icon: chat.pinned ? PinOff : Pin, run: () => updateChat(chat.id, { pinned: !chat.pinned }) },
          { label: "Download", icon: Download, run: () => download(`${chat.title.replace(/[\\/:*?"<>|…]/g, "").trim() || "chat"}.md`, toMarkdown(chat)) },
          { label: "Delete", icon: Trash2, danger: true, run: () => deleteChat(chat.id) },
        ]}
      />
    </li>
  );
}
