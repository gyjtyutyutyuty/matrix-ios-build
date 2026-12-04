// Strict reader for the small, textured GLB subset produced by our generator.
// Unsupported extensions or transforms leave the original SceneKit character intact.
#import <SceneKit/SceneKit.h>
#import <CommonCrypto/CommonDigest.h>
#import <UIKit/UIKit.h>
#import <math.h>
#import <stdint.h>
#import <string.h>

static uint32_t KGU32(const uint8_t *p) {uint32_t v;memcpy(&v,p,4);return CFSwapInt32LittleToHost(v);}
static uint16_t KGU16(const uint8_t *p) {uint16_t v;memcpy(&v,p,2);return CFSwapInt16LittleToHost(v);}
static NSArray *KGArray(id value) {return [value isKindOfClass:NSArray.class]?value:nil;}
static NSDictionary *KGDict(id value) {return [value isKindOfClass:NSDictionary.class]?value:nil;}
static BOOL KGInt(id value, NSUInteger *out) {
    if (![value isKindOfClass:NSNumber.class]) return NO;
    double n=[value doubleValue];
    if(!isfinite(n)||n<0||n>INT32_MAX||floor(n)!=n)return NO;
    *out=(NSUInteger)n;return YES;
}
static BOOL KGIndex(id value, NSArray *array, NSUInteger *out) {
    return array&&KGInt(value,out)&&*out<array.count;
}
static BOOL KGSpan(NSUInteger start,NSUInteger length,NSUInteger limit) {
    return start<=limit&&length<=limit-start;
}
static BOOL KGView(NSArray *views, id index, const uint8_t *binary, NSUInteger binaryLength,
                   NSUInteger *start, NSUInteger *length, NSUInteger *stride) {
    NSUInteger i,buffer=0,offset=0,size=0;
    if(!KGIndex(index,views,&i))return NO;
    NSDictionary *view=KGDict(views[i]);
    if(!view||!KGInt(view[@"buffer"],&buffer)||buffer!=0||
       !KGInt(view[@"byteLength"],&size)||
       (view[@"byteOffset"]&&!KGInt(view[@"byteOffset"],&offset))||
       !KGSpan(offset,size,binaryLength))return NO;
    NSUInteger step=0;
    if(view[@"byteStride"]&&!KGInt(view[@"byteStride"],&step))return NO;
    (void)binary;
    *start=offset;*length=size;*stride=step;return YES;
}
static BOOL KGAccessor(NSArray *accessors,NSArray *views,id index,const uint8_t *bin,NSUInteger binSize,
                       NSUInteger component,NSString *type,NSUInteger elementSize,
                       NSUInteger *count,NSUInteger *offset,NSUInteger *stride) {
    NSUInteger i,viewStart,viewLength,viewStride,componentType,amount,accessorOffset=0;
    if(!KGIndex(index,accessors,&i))return NO;
    NSDictionary *a=KGDict(accessors[i]);
    if(!a||a[@"sparse"]||!KGInt(a[@"componentType"],&componentType)||componentType!=component||
       ![a[@"type"] isEqual:type]||!KGInt(a[@"count"],&amount)||amount<1||amount>300000||
       (a[@"byteOffset"]&&!KGInt(a[@"byteOffset"],&accessorOffset))||
       !KGView(views,a[@"bufferView"],bin,binSize,&viewStart,&viewLength,&viewStride))return NO;
    NSUInteger step=viewStride?:elementSize;
    if(step<elementSize||step>256||accessorOffset>viewLength||viewLength-accessorOffset<elementSize||
       amount>1+(viewLength-accessorOffset-elementSize)/step ||
       !KGSpan(viewStart+accessorOffset,(amount-1)*step+elementSize,binSize))return NO;
    *count=amount;*offset=viewStart+accessorOffset;*stride=step;return YES;
}

static UIImage *KGImage(NSArray *images,NSArray *views,id textureIndex,NSArray *textures,
                        const uint8_t *bin,NSUInteger binSize) {
    NSUInteger t,i,start,length,stride;
    if(!KGIndex(textureIndex,textures,&t))return nil;
    NSDictionary *texture=KGDict(textures[t]);
    if(!KGIndex(texture[@"source"],images,&i))return nil;
    NSDictionary *image=KGDict(images[i]);
    if(![image[@"mimeType"] isEqual:@"image/png"]||
       !KGView(views,image[@"bufferView"],bin,binSize,&start,&length,&stride)||
       length<32||length>4000000||stride)return nil;
    NSData *data=[NSData dataWithBytes:bin+start length:length];
    UIImage *result=[UIImage imageWithData:data];
    if(!result||result.size.width<1||result.size.height<1||
       result.size.width>4096||result.size.height>4096)return nil;
    return result;
}

static SCNNode *KCNodeFromGLB(NSData *data) {
    if(data.length<28||data.length>12000000)return nil;
    const uint8_t *bytes=data.bytes;
    if(KGU32(bytes)!=0x46546c67||KGU32(bytes+4)!=2||KGU32(bytes+8)!=data.length)return nil;
    NSUInteger jsonSize=KGU32(bytes+12);
    if(KGU32(bytes+16)!=0x4e4f534a||jsonSize<2||jsonSize>1000000||
       !KGSpan(20,jsonSize,data.length)||!KGSpan(20+jsonSize,8,data.length))return nil;
    NSUInteger binHead=20+jsonSize,binSize=KGU32(bytes+binHead);
    if(KGU32(bytes+binHead+4)!=0x004e4942||!KGSpan(binHead+8,binSize,data.length)||
       binHead+8+binSize!=data.length)return nil;
    NSData *json=[NSData dataWithBytes:bytes+20 length:jsonSize];
    NSDictionary *document=KGDict([NSJSONSerialization JSONObjectWithData:json options:0 error:nil]);
    NSArray *meshes=KGArray(document[@"meshes"]),*accessors=KGArray(document[@"accessors"]);
    NSArray *views=KGArray(document[@"bufferViews"]),*materials=KGArray(document[@"materials"]);
    NSArray *images=KGArray(document[@"images"]),*textures=KGArray(document[@"textures"]);
    NSArray *buffers=KGArray(document[@"buffers"]),*nodes=KGArray(document[@"nodes"]);
    NSDictionary *asset=KGDict(document[@"asset"]);
    if(![asset[@"version"] isEqual:@"2.0"]||!meshes.count||meshes.count>128||
       !accessors.count||accessors.count>512||!views.count||views.count>1024||
       !materials.count||materials.count>128||!images.count||images.count>128||
       !textures.count||textures.count>128||buffers.count!=1||!nodes.count||nodes.count>256||
       KGArray(document[@"extensionsRequired"]).count)return nil;
    for(NSDictionary *node in nodes) if(!KGDict(node)||node[@"matrix"]||node[@"translation"]||
                                      node[@"rotation"]||node[@"scale"])return nil;
    const uint8_t *bin=bytes+binHead+8;
    SCNNode *root=SCNNode.node;
    NSUInteger totalTriangles=0;
    for(id meshValue in meshes) {
        NSDictionary *mesh=KGDict(meshValue);NSArray *primitives=KGArray(mesh[@"primitives"]);
        if(primitives.count!=1)return nil;
        NSDictionary *primitive=KGDict(primitives[0]),*attributes=KGDict(primitive[@"attributes"]);
        NSUInteger mode=4,pCount,pStart,pStride,uCount,uStart,uStride,iCount,iStart,iStride,materialIndex;
        if(!primitive||!attributes||
           (primitive[@"mode"]&&(!KGInt(primitive[@"mode"],&mode)||mode!=4))||
           !KGAccessor(accessors,views,attributes[@"POSITION"],bin,binSize,5126,@"VEC3",12,&pCount,&pStart,&pStride)||
           !KGAccessor(accessors,views,attributes[@"TEXCOORD_0"],bin,binSize,5126,@"VEC2",8,&uCount,&uStart,&uStride)||
           pCount!=uCount||
           !KGAccessor(accessors,views,primitive[@"indices"],bin,binSize,5123,@"SCALAR",2,&iCount,&iStart,&iStride)||
           iCount%3||iStride!=2||iCount>900000||!KGIndex(primitive[@"material"],materials,&materialIndex))return nil;
        totalTriangles+=iCount/3;if(totalTriangles>300000)return nil;
        NSMutableData *positions=[NSMutableData dataWithLength:pCount*12];
        NSMutableData *coordinates=[NSMutableData dataWithLength:pCount*8];
        for(NSUInteger j=0;j<pCount;j++) {
            float xyz[3],uv[2];
            memcpy(xyz,bin+pStart+j*pStride,12);memcpy(uv,bin+uStart+j*uStride,8);
            if(!isfinite(xyz[0])||!isfinite(xyz[1])||!isfinite(xyz[2])||
               fabsf(xyz[0])>10000||fabsf(xyz[1])>10000||fabsf(xyz[2])>10000||
               !isfinite(uv[0])||!isfinite(uv[1]))return nil;
            // glTF defines (0, 0) at the image's upper-left. SceneKit's
            // texture mapping for UIImage contents follows that same origin;
            // preserving T here keeps face-paint and clothing atlas UVs aligned.
            memcpy((uint8_t *)positions.mutableBytes+j*12,xyz,12);
            memcpy((uint8_t *)coordinates.mutableBytes+j*8,uv,8);
        }

        // This original GangGirl head is authored Y-up. The static exporter
        // treated it as Z-up, unlike the other outfit pieces. Match the exact
        // 928-vertex position stream, independent of UID, mesh order or texture.
        // This repairs old cached GLBs as well as fresh responses; changed or
        // already corrected meshes cannot match, so the rotation is never doubled.
        if(pCount==928) {
            unsigned char hash[CC_SHA256_DIGEST_LENGTH];
            CC_SHA256(positions.bytes,(CC_LONG)positions.length,hash);
            const unsigned char expected[32]={0xab,0x33,0xc8,0x17,0xce,0x58,0x0e,0x68,0xa0,0x89,0x7d,0xd1,0x5f,0x66,0x87,0x6f,0x5b,0x16,0x9d,0x5d,0x0d,0xec,0x2d,0xc8,0xe6,0xbe,0x87,0xb4,0x71,0xc6,0x19,0x8b};
            if(memcmp(hash,expected,sizeof(expected))==0) {
                float *p=positions.mutableBytes;
                for(NSUInteger j=0;j<pCount;j++) {float y=p[j*3+1],z=p[j*3+2];p[j*3+1]=-z;p[j*3+2]=y;}
            }
        }
        for(NSUInteger j=0;j<iCount;j++)if(KGU16(bin+iStart+j*2)>=pCount)return nil;
        NSDictionary *material=KGDict(materials[materialIndex]);
        NSDictionary *pbr=KGDict(material[@"pbrMetallicRoughness"]);
        NSDictionary *base=KGDict(pbr[@"baseColorTexture"]);
        UIImage *image=KGImage(images,views,base[@"index"],textures,bin,binSize);
        if(!image)return nil;
        SCNGeometrySource *vertex=[SCNGeometrySource geometrySourceWithData:positions semantic:SCNGeometrySourceSemanticVertex
            vectorCount:pCount floatComponents:YES componentsPerVector:3 bytesPerComponent:4 dataOffset:0 dataStride:12];
        SCNGeometrySource *uv=[SCNGeometrySource geometrySourceWithData:coordinates semantic:SCNGeometrySourceSemanticTexcoord
            vectorCount:pCount floatComponents:YES componentsPerVector:2 bytesPerComponent:4 dataOffset:0 dataStride:8];
        NSData *indices=[NSData dataWithBytes:bin+iStart length:iCount*2];
        SCNGeometryElement *element=[SCNGeometryElement geometryElementWithData:indices
            primitiveType:SCNGeometryPrimitiveTypeTriangles primitiveCount:iCount/3 bytesPerIndex:2];
        SCNGeometry *geometry=[SCNGeometry geometryWithSources:@[vertex,uv] elements:@[element]];
        SCNMaterial *surface=SCNMaterial.material;
        surface.lightingModelName=SCNLightingModelConstant;
        surface.diffuse.contents=image;
        surface.doubleSided=YES;
        if([material[@"alphaMode"] isEqual:@"BLEND"]) {
            surface.blendMode=SCNBlendModeAlpha;
            surface.writesToDepthBuffer=NO;
        }
        geometry.materials=@[surface];
        [root addChildNode:[SCNNode nodeWithGeometry:geometry]];
    }
    return root.childNodes.count?root:nil;
}
