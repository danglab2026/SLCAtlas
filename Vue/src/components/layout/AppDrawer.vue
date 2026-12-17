<script setup lang="ts">
import { routes } from 'vue-router/auto-routes'

const appStore = useAppStore()
const { drawer: drawerStored } = storeToRefs(appStore)

const { mobile } = useDisplay()
const drawer = computed({
  get() {
    return drawerStored.value || !mobile.value
  },
  set(val: boolean) {
    drawerStored.value = val
  },
})
const rail = computed(() => !drawerStored.value && !mobile.value)
const slcRoutes = routes.find(route => route.path === '/slcatlas')?.children || []
const sortedRoutes = slcRoutes.filter(route => route.meta?.icon).toSorted(
  (a, b) => (a.meta?.drawerIndex ?? 99) - (b.meta?.drawerIndex ?? 98),
)

const openedGroups = ref(sortedRoutes.filter(route => route.children?.some(child => child.meta?.icon))
  .map(route => String(route.name || route.path)))
drawerStored.value = !mobile.value
</script>

<template>
  <v-navigation-drawer
    v-model="drawer"
    :expand-on-hover="rail"
    :rail="rail"
    floating
  >
    <template #prepend>
      <v-list>
        <v-list-item class="pa-1">
          <template #prepend>
            <img src="/branding/slc-atlas-logo.svg?v=2" alt="SLC Atlas logo" class="slc-brand-icon" width="40" height="40" />
          </template>
          <v-list-item-title
            class="text-h5 font-weight-bold"
            style="line-height: 2rem; text-overflow: clip"
          >
            SLC <span class="text-primary">Atlas</span>
          </v-list-item-title>
        </v-list-item>
      </v-list>
    </template>
    <v-list v-model:opened="openedGroups" open-strategy="multiple" nav density="compact">
      <AppDrawerItem
        v-for="route in sortedRoutes"
        :key="route.name"
        :item="route"
      />
    </v-list>
    <v-spacer />
  </v-navigation-drawer>
</template>

<style>
.slc-brand-icon { display: block; flex-shrink: 0; margin: 0 12px 0 4px; }
.v-navigation-drawer {
  transition-property:
    box-shadow, transform, visibility, width, height, left, right, top, bottom,
    border-radius !important;
  overflow: hidden;
  &.v-navigation-drawer--rail {
    border-top-right-radius: 0px;
    border-bottom-right-radius: 0px;
    &.v-navigation-drawer--is-hovering {
      border-top-right-radius: 10px;
      border-bottom-right-radius: 10px;
      box-shadow:
        0px 1px 2px 0px rgb(0 0 0 / 30%),
        0px 1px 3px 1px rgb(0 0 0 / 15%);
    }
    &:not(.v-navigation-drawer--is-hovering) {
      .drawer-footer {
        transform: translateX(-160px);
      }
      .drawer-header-icon {
        height: 1em !important;
        width: 1em !important;
      }
      .v-list-group__items .v-list-item {
        padding-inline-start: 8px !important;
      }
    }
  }
  .v-navigation-drawer__content {
    overflow-y: hidden;
    &:hover {
      overflow-y: overlay;
    }
  }
  .drawer-footer {
    transition: all 0.2s;
    min-height: 30px;
  }
  .drawer-header-icon {
    opacity: 1 !important;
    height: 1.2em !important;
    width: 1.2em !important;
    transition: all 0.2s;
    margin-right: -4px;
  }
  .v-list-group__items {
    --v-list-indent: 28px;
  }
  .v-list-item {
    transition: all 0.2s;
  }
}
</style>
