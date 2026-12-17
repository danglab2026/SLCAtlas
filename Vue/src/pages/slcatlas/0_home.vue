<script setup lang="ts">
import { ref, onMounted, onUnmounted } from 'vue'
import { useRouter } from 'vue-router'
import { geneInformationLocation } from '@/utils/geneCatalogue'

definePage({ meta: { icon: 'mdi-home', title: 'Home', drawerIndex: 0 } })
const router = useRouter()
const activeSlide = ref(0)
const slides = [0, 1, 2, 3, 4].map(number => ({
  src: `/home/Home_Fig${number}-20260917.webp`,
  alt: `SLC Atlas research and analysis overview, slide ${number + 1} of 5`,
}))
let timer: ReturnType<typeof setInterval> | undefined
function startTimer() {
  clearInterval(timer)
  timer = setInterval(() => { activeSlide.value = (activeSlide.value + 1) % slides.length }, 6000)
}
function selectSlide(index: number) {
  activeSlide.value = (index + slides.length) % slides.length
  startTimer()
}
onMounted(startTimer)
onUnmounted(() => clearInterval(timer))
function exploreGene(gene: string) { router.push(geneInformationLocation(gene)) }
</script>

<template>
  <section class="home-page">
    <header class="home-brand">
      <div class="home-wordmark">
        <img src="/branding/slc-atlas-logo.svg?v=2" alt="" width="96" height="96" />
        <h1>SLC <span>Atlas</span></h1>
      </div>
      <p>A comprehensive database and analysis platform for solute carriers</p>
    </header>
    <v-card class="gene-search-card gene-search-host-card" elevation="2">
      <h2 class="text-h6 font-weight-bold mb-3">Explore an SLC gene</h2>
      <GeneSearch @explore="exploreGene" />
    </v-card>
    <section class="home-carousel" aria-label="SLC Atlas overview" aria-roledescription="carousel">
      <div class="carousel-stage">
        <div class="slide-frame">
          <img v-for="(slide, index) in slides" v-show="index === activeSlide" :key="slide.src"
            :src="slide.src" :alt="slide.alt" class="home-slide" width="2366" height="1419"
            :fetchpriority="index === 0 ? 'high' : 'auto'" decoding="async" />
        </div>
        <v-btn class="slide-arrow slide-arrow--previous" icon="mdi-chevron-left" aria-label="Previous slide"
          @click="selectSlide(activeSlide - 1)" />
        <v-btn class="slide-arrow slide-arrow--next" icon="mdi-chevron-right" aria-label="Next slide"
          @click="selectSlide(activeSlide + 1)" />
      </div>
      <div class="slide-indicators">
        <button v-for="(_, index) in slides" :key="index" type="button"
          :class="['slide-indicator', { active: index === activeSlide }]"
          :aria-label="`Show slide ${index + 1}`" :aria-current="index === activeSlide ? 'true' : undefined"
          @click="selectSlide(index)" />
      </div>
    </section>
  </section>
</template>

<style scoped>
.home-page { width: 100%; max-width: 1720px; min-width: 0; margin: 0 auto; padding: 24px clamp(64px, 4vw, 80px) 32px; }
.home-brand { text-align: center; margin-bottom: 24px; }
.home-wordmark { display: inline-flex; align-items: center; justify-content: center; gap: 16px; border-bottom: 2px solid currentColor; padding: 0 24px 8px; }
.home-wordmark img { width: clamp(56px, 7vw, 96px); height: auto; }
.home-wordmark h1 { font-size: clamp(36px, 4.5vw, 60px); font-weight: 600; line-height: 1.2; white-space: nowrap; }
.home-wordmark h1 span { color: #00aeef; }
.home-brand p { font-size: clamp(14px, 1.6vw, 21px); margin-top: 10px; color: rgb(var(--v-theme-on-surface), .72); }
.gene-search-card { padding: 24px; margin-bottom: 24px; border-radius: 12px; }
.home-carousel { width: calc(100% + 120px); margin-inline: -60px; }
.carousel-stage { display: grid; grid-template-columns: 48px minmax(0, 1fr) 48px; gap: 12px; align-items: center; }
.slide-frame { grid-column: 2; grid-row: 1; background: white; border-radius: 8px; overflow: hidden; }
.home-slide { display: block; width: 100%; height: auto; object-fit: contain; }
.slide-arrow { position: static; transform: none; background: rgba(255,255,255,.9) !important; color: #236580; }
.slide-arrow--previous { grid-column: 1; grid-row: 1; }
.slide-arrow--next { grid-column: 3; grid-row: 1; }
.slide-indicators { display: flex; justify-content: center; gap: 12px; padding: 16px; }
.slide-indicator { width: 12px; height: 12px; border-radius: 50%; background: #aebdc5; cursor: pointer; }
.slide-indicator.active { background: #00aeef; }
@media (max-width: 600px) {
  .home-page { padding-inline: 44px; }
  .home-wordmark { gap: 8px; padding-inline: 8px; }
  .gene-search-card { padding: 16px; }
  .home-carousel { width: calc(100% + 72px); margin-inline: -36px; }
  .carousel-stage { grid-template-columns: 32px minmax(0, 1fr) 32px; gap: 4px; }
  .slide-arrow { width: 32px; height: 32px; }
}
</style>
