import { defineRailway, github, project, service } from "railway/iac";
// This repository manages only its own resources in the environment. Other
// repositories export their own partial name.
// See https://docs.railway.com/infrastructure-as-code#multi-repo-projects
export const partial = "rankzy";
export default defineRailway(() => {
  const rankzy = service("rankzy", {
    source: github("mumarsabir97-rgb/rankzy", { branch: "main", checkSuites: false }),
    build: { buildEnvironment: "V3", builder: "RAILPACK" },
    start: "bin/rails server -b 0.0.0.0",
    healthcheck: "/up",
    healthcheckTimeout: 120,
    preDeploy: "bin/rails db:prepare",
    replicas: { "iad": 1 },
    domains: ["rankzy.live"],
  });

  return project("adaptable-appreciation", {
    variables: { managed: false },
    resources: [rankzy],
  });
});
