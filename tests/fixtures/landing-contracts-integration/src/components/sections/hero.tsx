import Image from "next/image";

export default function Hero() {
  return (
    <section
      className="min-h-[600px] px-8 py-16 bg-neutral-100 bg-cover bg-center"
      style={{ backgroundImage: "url(/images/hero/hero-bg.png)" }}
    >
      <div className="max-w-[1440px] mx-auto flex items-center gap-4">
        <Image src="/images/hero/logo.svg" alt="Logo" width={40} height={40} />
        <span className="text-xl font-bold">Demo Landing</span>
      </div>
      <h1 className="mt-8 text-6xl font-bold max-md:text-4xl">Welcome to Demo</h1>
      <p className="mt-4 text-2xl text-neutral-600 max-md:text-base">
        Test landing for contract integration
      </p>
      <button className="mt-8 px-6 py-3 bg-blue-600 text-white rounded-lg">
        Get Started
      </button>
    </section>
  );
}
