<template>
  <footer class="site-footer">
    <div class="site-legal text-caption">
      <span>Copyright © 2026. Dang Lab</span>
      <a href="https://beian.miit.gov.cn/" target="_blank" rel="noopener noreferrer">XXX.XX</a>
      <a
        class="police-filing"
        href="https://beian.mps.gov.cn/#/query/webSearch?code=XXX.XX"
        target="_blank"
        rel="noopener noreferrer"
      >
        <img src="/备案图标.png" alt="公安备案图标" width="18" height="20" />
        <span>XXX.XX</span>
      </a>
    </div>
  </footer>
</template>
<style scoped>
.site-footer { flex: none; padding: 20px 16px; width: 100%; }
.site-legal { display: flex; justify-content: center; align-items: center; flex-wrap: wrap; gap: 8px 16px; padding: 5px 0; font-weight: 400; text-align: center; }
.site-legal a { color: inherit; text-decoration: none; }
.site-legal a:hover { text-decoration: underline; }
.police-filing { display: inline-flex; align-items: center; gap: 5px; }
.police-filing img { display: block; flex: none; }
</style>
