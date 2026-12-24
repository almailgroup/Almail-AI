import { Globe, Image, Lightbulb, type LucideIcon } from "lucide-react";
import type { Tool } from "./types";

/** `busy` is shown while waiting for the first words of a reply. */
export const TOOLS: Record<Tool, { label: string; busy: string; icon: LucideIcon }> = {
  search: { label: "Search the web", busy: "Searching the web", icon: Globe },
  think: { label: "Think longer", busy: "Thinking it through", icon: Lightbulb },
  image: { label: "Create an image", busy: "Creating your image", icon: Image },
};

export const TOOL_IDS = Object.keys(TOOLS) as Tool[];
