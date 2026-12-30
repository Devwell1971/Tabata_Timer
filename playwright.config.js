import {defineConfig} from "@playwright/test";
export default defineConfig({
  testDir:"./tests",
  testMatch:"*.spec.js",
  timeout:25000,
  expect:{timeout:8000},
  reporter:[["list"],["html",{open:"never"}]],
  use:{baseURL:"http://127.0.0.1:4173",trace:"retain-on-failure",screenshot:"only-on-failure"},
  projects:[
    {name:"desktop-chromium",use:{browserName:"chromium",viewport:{width:1440,height:900}}},
    {name:"mobile-chromium",use:{browserName:"chromium",viewport:{width:390,height:844},isMobile:true,hasTouch:true,deviceScaleFactor:2}}
  ],
  webServer:{command:"python3 -m http.server 4173 --bind 127.0.0.1",url:"http://127.0.0.1:4173",reuseExistingServer:!process.env.CI,timeout:20000}
});
