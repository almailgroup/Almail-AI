import { Lightbulb, type LucideIcon } from "lucide-react";
import type { Tool } from "./types";

/** Only tools that really work are listed. Their names are in src/i18n. */
export const TOOL_ICONS: Record<Tool, LucideIcon> = { think: Lightbulb };
export const TOOLS = Object.keys(TOOL_ICONS) as Tool[];
