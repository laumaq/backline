import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  // Build autonome pour le déploiement en conteneur (voir Dockerfile).
  output: "standalone",
};

export default nextConfig;
