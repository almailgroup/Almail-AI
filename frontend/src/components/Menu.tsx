import type { LucideIcon } from "lucide-react";
import { type KeyboardEvent, type ReactNode, useId, useRef, useState } from "react";

export interface MenuItem {
  label: string;
  icon: LucideIcon;
  run: () => void;
  danger?: boolean;
  /** Set for items that switch on and off. */
  checked?: boolean;
}

interface MenuProps {
  label: string;
  trigger: ReactNode;
  items: MenuItem[];
  className?: string;
}

const MENU_WIDTH = 208;
const ITEM_HEIGHT = 40;

/**
 * A button that opens a list of actions. Built on the browser's own popover,
 * which handles closing on Escape or an outside click and always sits on top.
 */
export function Menu({ label, trigger, items, className = "icon-button" }: MenuProps) {
  const id = useId();
  const buttonRef = useRef<HTMLButtonElement>(null);
  const menuRef = useRef<HTMLDivElement>(null);
  const [open, setOpen] = useState(false);

  const place = () => {
    const button = buttonRef.current!.getBoundingClientRect();
    const style = menuRef.current!.style;
    const fitsBelow = button.bottom + items.length * ITEM_HEIGHT + 24 < window.innerHeight;
    style.width = `${MENU_WIDTH}px`;
    const left = document.dir === "rtl" ? button.right - MENU_WIDTH : button.left;
    style.left = `${Math.max(8, Math.min(left, window.innerWidth - MENU_WIDTH - 8))}px`;
    style.top = fitsBelow ? `${button.bottom + 6}px` : "auto";
    style.bottom = fitsBelow ? "auto" : `${window.innerHeight - button.top + 6}px`;
  };

  const onKeyDown = (event: KeyboardEvent) => {
    const step = { ArrowDown: 1, ArrowUp: -1 }[event.key];
    if (!step) return;
    event.preventDefault();
    const buttons = [...menuRef.current!.querySelectorAll("button")];
    const index = buttons.indexOf(document.activeElement as HTMLButtonElement);
    buttons[(index + step + buttons.length) % buttons.length]?.focus();
  };

  return (
    <>
      <button
        ref={buttonRef}
        type="button"
        className={className}
        popoverTarget={id}
        aria-label={label}
        aria-haspopup="menu"
        aria-expanded={open}
      >
        {trigger}
      </button>
      <div
        ref={menuRef}
        id={id}
        popover="auto"
        role="menu"
        aria-label={label}
        className="menu"
        onKeyDown={onKeyDown}
        onBeforeToggle={(event) => event.newState === "open" && place()}
        onToggle={(event) => {
          setOpen(event.newState === "open");
          if (event.newState === "open") menuRef.current?.querySelector("button")?.focus();
        }}
      >
        {items.map(({ label, icon: Icon, run, danger, checked }) => (
          <button
            key={label}
            type="button"
            role={checked === undefined ? "menuitem" : "menuitemcheckbox"}
            aria-checked={checked}
            className="menu-item"
            data-danger={danger || undefined}
            onClick={() => {
              menuRef.current?.hidePopover();
              run();
            }}
          >
            <Icon />
            {label}
          </button>
        ))}
      </div>
    </>
  );
}
