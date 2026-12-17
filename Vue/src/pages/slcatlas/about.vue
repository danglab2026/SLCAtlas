<script setup lang="ts">
import '@/styles/resources.css'
definePage({ meta: { icon: 'mdi-information-outline', title: 'About', drawerIndex: 7 } })
</script>
<template>
  <article class="resource-page about-page">
    <h1>About</h1>
    <section class="resource-card">
      <h2>About SLC Atlas</h2>
      <p>SLC Atlas is a database and analysis platform for solute carriers (SLCs). It brings together single-cell expression resources from 16 species and TCGA cancer data to support exploration of SLC expression across tissues, cell types and cancer contexts.</p>
      <p>Users can retrieve gene information, visualize single-cell expression, explore tissue-specific SLCs (TS SLCs) and cell type-specific SLCs (CTS SLCs), and investigate tumor–normal expression, clinical stage, overall survival and somatic mutations. Precomputed expression summaries and visualizations make these resources accessible without requiring users to process the original single-cell matrices.</p>
    </section>
    <section class="resource-card"><h2>How to cite SLC Atlas</h2><div data-citation class="citation-space"></div></section>
    <section class="resource-card"><h2>Contact us</h2><p>If you have any questions, feedback or suggestions about SLC Atlas, please contact us at XXX.XX.</p></section>
    <section class="resource-card">
      <h2>Acknowledgments</h2>
      <p>This work was supported by the following grants and funding sources:</p>
      <ul>
        <li>National Natural Science Foundation of China (22137002 to Y.D.)</li>
        <li>Major Program of the National Natural Science Foundation of China (22494704 to Y.D., 22494702 to L.Z.)</li>
        <li>National Natural Science Foundation of China – The Science and Technology Development Fund (NSFC-FDCT Project) (22461160267 to Y.D.)</li>
        <li>Integrated Project of the National Natural Science Foundation of China (92353303 to Y.D.)</li>
        <li>Key Project of Chongqing Technological Innovation and Application Development (CSTB2023TIAD-KPX0049 to L.Z.)</li>
      </ul>
      <p>The computational work in this study was partially supported by the Supercomputing Center of the Information Center of Chongqing Medical University.</p>
    </section>
  </article>
</template>
<style scoped>.about-page { max-width: 1200px; }.citation-space { min-height: 30px; }</style>
