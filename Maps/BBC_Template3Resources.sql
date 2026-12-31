-- Only for authored deposits on Template 3. No random resource generation.
INSERT OR IGNORE INTO Resource_ValidTerrains (ResourceType,TerrainType)
SELECT ResourceType,'TERRAIN_GRASS' FROM Resources WHERE ResourceType IN ('RESOURCE_SUK_CAMEL','RESOURCE_TIGER');
INSERT OR IGNORE INTO Resource_ValidTerrains (ResourceType,TerrainType)
SELECT ResourceType,'TERRAIN_DESERT' FROM Resources WHERE ResourceType='RESOURCE_SAFFRON';
INSERT OR IGNORE INTO Resource_ValidFeatures (ResourceType,FeatureType)
VALUES ('RESOURCE_WHEAT','FEATURE_FLOODPLAINS_GRASSLAND');
