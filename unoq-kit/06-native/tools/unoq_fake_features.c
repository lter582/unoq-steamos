/* unoq_fake_features: Vulkan implicit layer for Arduino UNO Q (Adreno 702 / Turnip).
 * DXVK refuses the A702 because a few core features are missing (depthBiasClamp, geometryShader,
 * multiViewport, textureCompressionBC). Direct3D 9 content never needs them, so this layer reports
 * them as supported and strips them again (when the device lacks them) before vkCreateDevice.
 * Enabled only when UNOQ_FAKE_FEATURES=1 (see the JSON manifest).
 * build: gcc -shared -fPIC -O2 -march=armv8-a -mno-outline-atomics -o libunoq_fake_features.so unoq_fake_features.c */
#include <vulkan/vulkan.h>
#include <vulkan/vk_layer.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define EXPORT __attribute__((visibility("default")))
#define MAXH 32

typedef struct {
    void *key;
    VkInstance inst;
    PFN_vkGetInstanceProcAddr gipa;
    PFN_vkGetPhysicalDeviceFeatures feat;
    PFN_vkGetPhysicalDeviceFeatures2 feat2;
    PFN_vkGetPhysicalDeviceFeatures2 feat2khr;
} inst_ent;

typedef struct {
    void *key;
    PFN_vkGetDeviceProcAddr gdpa;
} dev_ent;

static inst_ent insts[MAXH];
static dev_ent devs[MAXH];
static int ninst, ndev;
static pthread_mutex_t lk = PTHREAD_MUTEX_INITIALIZER;

static void *dkey(const void *h) { return h ? *(void *const *)h : NULL; }

static inst_ent *find_inst(const void *h) {
    void *k = dkey(h);
    inst_ent *r = NULL;
    pthread_mutex_lock(&lk);
    for (int i = 0; i < MAXH; i++)
        if (insts[i].key == k) { r = &insts[i]; break; }
    pthread_mutex_unlock(&lk);
    return r;
}

static dev_ent *find_dev(const void *h) {
    void *k = dkey(h);
    dev_ent *r = NULL;
    pthread_mutex_lock(&lk);
    for (int i = 0; i < MAXH; i++)
        if (devs[i].key == k) { r = &devs[i]; break; }
    pthread_mutex_unlock(&lk);
    return r;
}

static void fake(VkPhysicalDeviceFeatures *f) {
    f->depthBiasClamp = VK_TRUE;
    f->geometryShader = VK_TRUE;
    f->multiViewport = VK_TRUE;
    f->textureCompressionBC = VK_TRUE;
}

static void strip(VkPhysicalDeviceFeatures *f, const VkPhysicalDeviceFeatures *real) {
    if (!real->depthBiasClamp) f->depthBiasClamp = VK_FALSE;
    if (!real->geometryShader) f->geometryShader = VK_FALSE;
    if (!real->multiViewport) f->multiViewport = VK_FALSE;
    if (!real->textureCompressionBC) f->textureCompressionBC = VK_FALSE;
}

static VKAPI_ATTR void VKAPI_CALL l_GetPhysicalDeviceFeatures(VkPhysicalDevice pd, VkPhysicalDeviceFeatures *f) {
    inst_ent *e = find_inst(pd);
    if (!e || !e->feat) return;
    e->feat(pd, f);
    fake(f);
}

static VKAPI_ATTR void VKAPI_CALL l_GetPhysicalDeviceFeatures2(VkPhysicalDevice pd, VkPhysicalDeviceFeatures2 *f) {
    inst_ent *e = find_inst(pd);
    if (!e) return;
    PFN_vkGetPhysicalDeviceFeatures2 fn = e->feat2 ? e->feat2 : e->feat2khr;
    if (!fn) return;
    fn(pd, f);
    fake(&f->features);
}

static VKAPI_ATTR VkResult VKAPI_CALL l_CreateInstance(const VkInstanceCreateInfo *ci, const VkAllocationCallbacks *a, VkInstance *out) {
    VkLayerInstanceCreateInfo *chain = (VkLayerInstanceCreateInfo *)ci->pNext;
    while (chain && !(chain->sType == VK_STRUCTURE_TYPE_LOADER_INSTANCE_CREATE_INFO && chain->function == VK_LAYER_LINK_INFO))
        chain = (VkLayerInstanceCreateInfo *)chain->pNext;
    if (!chain) return VK_ERROR_INITIALIZATION_FAILED;
    PFN_vkGetInstanceProcAddr gipa = chain->u.pLayerInfo->pfnNextGetInstanceProcAddr;
    chain->u.pLayerInfo = chain->u.pLayerInfo->pNext;
    PFN_vkCreateInstance create = (PFN_vkCreateInstance)gipa(VK_NULL_HANDLE, "vkCreateInstance");
    if (!create) return VK_ERROR_INITIALIZATION_FAILED;
    VkResult r = create(ci, a, out);
    if (r != VK_SUCCESS) return r;
    pthread_mutex_lock(&lk);
    inst_ent *e = &insts[ninst++ % MAXH];
    e->key = dkey(*out);
    e->inst = *out;
    e->gipa = gipa;
    e->feat = (PFN_vkGetPhysicalDeviceFeatures)gipa(*out, "vkGetPhysicalDeviceFeatures");
    e->feat2 = (PFN_vkGetPhysicalDeviceFeatures2)gipa(*out, "vkGetPhysicalDeviceFeatures2");
    e->feat2khr = (PFN_vkGetPhysicalDeviceFeatures2)gipa(*out, "vkGetPhysicalDeviceFeatures2KHR");
    pthread_mutex_unlock(&lk);
    return VK_SUCCESS;
}

static VKAPI_ATTR VkResult VKAPI_CALL l_CreateDevice(VkPhysicalDevice pd, const VkDeviceCreateInfo *ci, const VkAllocationCallbacks *a, VkDevice *out) {
    inst_ent *e = find_inst(pd);
    VkLayerDeviceCreateInfo *chain = (VkLayerDeviceCreateInfo *)ci->pNext;
    while (chain && !(chain->sType == VK_STRUCTURE_TYPE_LOADER_DEVICE_CREATE_INFO && chain->function == VK_LAYER_LINK_INFO))
        chain = (VkLayerDeviceCreateInfo *)chain->pNext;
    if (!e || !chain) return VK_ERROR_INITIALIZATION_FAILED;
    PFN_vkGetInstanceProcAddr gipa = chain->u.pLayerInfo->pfnNextGetInstanceProcAddr;
    PFN_vkGetDeviceProcAddr gdpa = chain->u.pLayerInfo->pfnNextGetDeviceProcAddr;
    chain->u.pLayerInfo = chain->u.pLayerInfo->pNext;
    PFN_vkCreateDevice create = (PFN_vkCreateDevice)gipa(e->inst, "vkCreateDevice");
    if (!create) return VK_ERROR_INITIALIZATION_FAILED;

    VkPhysicalDeviceFeatures real;
    memset(&real, 0, sizeof real);
    if (e->feat) e->feat(pd, &real);

    VkDeviceCreateInfo c = *ci;
    VkPhysicalDeviceFeatures ef;
    if (c.pEnabledFeatures) {
        ef = *c.pEnabledFeatures;
        strip(&ef, &real);
        c.pEnabledFeatures = &ef;
    }
    VkPhysicalDeviceFeatures2 *f2 = NULL;
    VkPhysicalDeviceFeatures saved;
    for (VkBaseOutStructure *p = (VkBaseOutStructure *)c.pNext; p; p = p->pNext)
        if (p->sType == VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2) { f2 = (VkPhysicalDeviceFeatures2 *)p; break; }
    if (f2) {
        saved = f2->features;
        strip(&f2->features, &real);
    }
    VkResult r = create(pd, &c, a, out);
    if (f2) f2->features = saved;
    if (r != VK_SUCCESS) return r;
    pthread_mutex_lock(&lk);
    dev_ent *d = &devs[ndev++ % MAXH];
    d->key = dkey(*out);
    d->gdpa = gdpa;
    pthread_mutex_unlock(&lk);
    return VK_SUCCESS;
}

static VKAPI_ATTR PFN_vkVoidFunction VKAPI_CALL l_GetDeviceProcAddr(VkDevice dev, const char *name);

static VKAPI_ATTR PFN_vkVoidFunction VKAPI_CALL l_GetInstanceProcAddr(VkInstance inst, const char *name) {
    if (!strcmp(name, "vkGetInstanceProcAddr")) return (PFN_vkVoidFunction)l_GetInstanceProcAddr;
    if (!strcmp(name, "vkCreateInstance")) return (PFN_vkVoidFunction)l_CreateInstance;
    if (!strcmp(name, "vkGetDeviceProcAddr")) return (PFN_vkVoidFunction)l_GetDeviceProcAddr;
    if (!strcmp(name, "vkCreateDevice")) return (PFN_vkVoidFunction)l_CreateDevice;
    if (!strcmp(name, "vkGetPhysicalDeviceFeatures")) return (PFN_vkVoidFunction)l_GetPhysicalDeviceFeatures;
    if (!strcmp(name, "vkGetPhysicalDeviceFeatures2") || !strcmp(name, "vkGetPhysicalDeviceFeatures2KHR"))
        return (PFN_vkVoidFunction)l_GetPhysicalDeviceFeatures2;
    if (!inst) return NULL;
    inst_ent *e = find_inst(inst);
    return e ? e->gipa(inst, name) : NULL;
}

static VKAPI_ATTR PFN_vkVoidFunction VKAPI_CALL l_GetDeviceProcAddr(VkDevice dev, const char *name) {
    if (!strcmp(name, "vkGetDeviceProcAddr")) return (PFN_vkVoidFunction)l_GetDeviceProcAddr;
    dev_ent *d = find_dev(dev);
    return d ? d->gdpa(dev, name) : NULL;
}

EXPORT VKAPI_ATTR VkResult VKAPI_CALL vkNegotiateLoaderLayerInterfaceVersion(VkNegotiateLayerInterface *p) {
    if (p->loaderLayerInterfaceVersion > 2) p->loaderLayerInterfaceVersion = 2;
    p->pfnGetInstanceProcAddr = l_GetInstanceProcAddr;
    p->pfnGetDeviceProcAddr = l_GetDeviceProcAddr;
    p->pfnGetPhysicalDeviceProcAddr = NULL;
    return VK_SUCCESS;
}
