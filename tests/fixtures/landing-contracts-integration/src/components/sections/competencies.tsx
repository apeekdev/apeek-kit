import Image from "next/image";

// Desktop: 3 different categories
const CATEGORIES_DESKTOP = [
  { title: "Mobile Apps", icon: "/images/competencies/icon-analytics.svg" },
  { title: "Web Platforms", icon: "/images/competencies/icon-design.svg" },
  { title: "UX/UI", icon: null },
] as const;

// Mobile: 2 different categories (per figma-extract/Competencies_mobile.md)
const CATEGORIES_MOBILE = [
  { title: "Analytics", icon: "/images/competencies/icon-analytics.svg" },
  { title: "Design", icon: "/images/competencies/icon-design.svg" },
] as const;

export default function Competencies() {
  return (
    <section className="px-8 py-16 max-w-[1440px] mx-auto">
      {/* Desktop view — 3 categories */}
      <div className="hidden md:block">
        <h2 className="text-5xl font-bold">Our Services</h2>
        <div className="mt-8 grid grid-cols-3 gap-6">
          {CATEGORIES_DESKTOP.map((cat) => (
            <div key={cat.title} className="p-6 bg-neutral-50 rounded-xl">
              {cat.icon && (
                <Image src={cat.icon} alt="" width={48} height={48} />
              )}
              <h3 className="mt-4 text-xl">{cat.title}</h3>
            </div>
          ))}
        </div>
      </div>
      {/* Mobile view — 2 different categories */}
      <div className="md:hidden">
        <h2 className="text-3xl font-bold">Areas</h2>
        <div className="mt-6 flex flex-col gap-4">
          {CATEGORIES_MOBILE.map((cat) => (
            <div key={cat.title} className="p-4 bg-neutral-50 rounded-lg">
              <Image src={cat.icon} alt="" width={32} height={32} />
              <h3 className="mt-2 text-lg">{cat.title}</h3>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}
