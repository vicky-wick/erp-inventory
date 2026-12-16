import { cn } from "./button";
import type { Category } from "@/types";

/** Horizontally scrollable category filter: "All" + one chip per category. */
export function CategoryChips({
  categories,
  value,
  onChange,
  className,
}: {
  categories: Category[] | undefined;
  value: string;
  onChange: (id: string) => void;
  className?: string;
}) {
  if (!categories || categories.length === 0) return null;
  const chip = (active: boolean) =>
    cn(
      "shrink-0 whitespace-nowrap rounded-full border px-3.5 py-1.5 text-xs font-medium transition-colors",
      active ? "border-accent bg-accent text-white shadow-xs" : "border-line bg-surface text-foreground hover:border-accent/50"
    );
  return (
    <div className={cn("-mx-1 flex gap-2 overflow-x-auto px-1 pb-1 [scrollbar-width:none]", className)}>
      <button type="button" onClick={() => onChange("")} className={chip(!value)}>
        All
      </button>
      {categories.map((c) => (
        <button key={c.id} type="button" onClick={() => onChange(value === c.id ? "" : c.id)} className={chip(value === c.id)}>
          {c.name}
          {typeof c.product_count === "number" && (
            <span className={cn("ml-1.5 tabular", value === c.id ? "text-white/80" : "text-muted-foreground")}>{c.product_count}</span>
          )}
        </button>
      ))}
    </div>
  );
}
