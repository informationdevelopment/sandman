/**
 * @fileoverview
 * This script updates a User-Defined Field (UDF) on Datto RMM devices
 * based on the value of another UDF.
 *
 * SCALABILITY NOTE:
 * This script is designed for small to medium-sized estates. It fetches all
 * devices from the API and stores them in an array in memory before processing.
 * While this is efficient for thousands of devices, it is not recommended for
 * very large estates (e.g., over 30,000 devices).
 *
 * Assuming each device record could be 1-10 KB, an estate of 30,000 devices
 * could consume between 30 MB and 300 MB of RAM. This is well within the
 * default limits of Node.js, but for massive estates, a more scalable approach
 * that processes devices page-by-page would be advisable to keep memory
 * usage low and consistent.
 */
require('dotenv').config();
const axios = require('axios');

const {
    API_PUBLIC_KEY,
    API_SECRET_KEY,
    API_BASE_URL,
    READ_UDF_NAME,
    READ_UDF_VALUE,
    WRITE_UDF_NAME,
    WRITE_UDF_VALUE,
} = process.env;

// A simple in-memory cache for the access token
const tokenCache = {
    token: null,
    expiresAt: 0,
};

/**
 * Gets an access token from the Datto RMM API.
 * It uses an in-memory cache to avoid requesting a token for every run.
 * @returns {Promise<string>} The access token.
 */
async function getAccessToken() {
    if (tokenCache.token && tokenCache.expiresAt > Date.now()) {
        console.log('Using cached access token.');
        return tokenCache.token;
    }

    console.log('Requesting new access token...');
    try {
        const params = new URLSearchParams();
        params.append('grant_type', 'password');
        params.append('client_id', 'public-client');
        params.append('client_secret', 'public');
        params.append('username', API_PUBLIC_KEY);
        params.append('password', API_SECRET_KEY);

        const response = await axios.post(`${API_BASE_URL}/auth/oauth/token`, params, {
            headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
            },
        });

        const { access_token, expires_in } = response.data;
        tokenCache.token = access_token;
        // Set expiry to 1 minute before it actually expires
        tokenCache.expiresAt = Date.now() + (expires_in - 60) * 1000;
        console.log('Successfully retrieved new access token.');
        return access_token;
    } catch (error) {
        console.error('Error getting access token:', error.response ? error.response.data : error.message);
        throw new Error('Failed to get access token.');
    }
}

/**
 * Fetches all devices from the Datto RMM account, handling pagination.
 * NOTE: This function loads all devices into memory. For very large estates
 * (>30,000 devices), this may lead to high memory usage.
 * @param {import('axios').AxiosInstance} apiClient - The axios instance with auth.
 * @returns {Promise<any[]>} A list of all devices.
 */
async function getAllDevices(apiClient) {
    console.log('Fetching all devices...');
    let devices = [];
    let nextPageUrl = '/v2/account/devices';

    while (nextPageUrl) {
        try {
            console.log(`Fetching from: ${nextPageUrl}`);
            const response = await apiClient.get(nextPageUrl);
            const pageDevices = response.data.devices;
            devices = devices.concat(pageDevices);
            nextPageUrl = response.data.pageDetails.nextPageUrl;
        } catch (error) {
            console.error('Error fetching devices:', error.response ? error.response.data : error.message);
            throw new Error('Failed to fetch devices.');
        }
    }

    console.log(`Found a total of ${devices.length} devices.`);
    return devices;
}

/**
 * Updates a UDF for a specific device.
 * @param {import('axios').AxiosInstance} apiClient - The axios instance with auth.
 * @param {string} deviceUid - The UID of the device to update.
 * @param {string} udfName - The name of the UDF to update.
 * @param {string} udfValue - The new value for the UDF.
 */
async function updateDeviceUdf(apiClient, deviceUid, udfName, udfValue) {
    console.log(`Updating UDF "${udfName}" for device ${deviceUid}...`);
    try {
        await apiClient.post(`/v2/device/${deviceUid}/udf`, [{
            name: udfName,
            value: udfValue,
        }]);
        console.log(`Successfully updated UDF for device ${deviceUid}.`);
    } catch (error) {
        console.error(`Error updating UDF for device ${deviceUid}:`, error.response ? error.response.data : error.message);
    }
}


/**
 * Main function to run the UDF reset logic.
 */
async function run() {
    console.log('Starting UDF reset process...');

    if (!API_PUBLIC_KEY || !API_SECRET_KEY || !API_BASE_URL || !READ_UDF_NAME || !READ_UDF_VALUE || !WRITE_UDF_NAME || !WRITE_UDF_VALUE) {
        console.error('Missing required environment variables. Please check your .env file.');
        // Provide instructions to the user on how to create the .env file
        console.log(`
Please create a .env file in the 'udf-reset' directory with the following content:

# Datto RMM API Configuration
API_PUBLIC_KEY="your_public_key"
API_SECRET_KEY="your_secret_key"
API_BASE_URL="https://zinfandel-api.centrastage.net/api" # Or your region-specific URL

# UDF Configuration
# The UDF to check on devices
READ_UDF_NAME="The UDF to read"
# The value to check for in the READ_UDF_NAME
READ_UDF_VALUE="The value to match"
# The UDF to update on matching devices
WRITE_UDF_NAME="The UDF to write"
# The value to write to the WRITE_UDF_NAME
WRITE_UDF_VALUE="The new value to set"
`);
        return;
    }


    const accessToken = await getAccessToken();

    const apiClient = axios.create({
        baseURL: `${API_BASE_URL}/api`,
        headers: {
            'Authorization': `Bearer ${accessToken}`,
            'Content-Type': 'application/json',
        },
    });

    const allDevices = await getAllDevices(apiClient);

    const devicesToUpdate = allDevices.filter(device => {
        if (!device.udfs || !Array.isArray(device.udfs)) {
            return false;
        }
        const readUdf = device.udfs.find(udf => udf.name === READ_UDF_NAME);
        return readUdf && readUdf.value === READ_UDF_VALUE;
    });

    console.log(`Found ${devicesToUpdate.length} devices to update.`);

    if (devicesToUpdate.length === 0) {
        console.log('No devices match the criteria. Exiting.');
        return;
    }

    for (const device of devicesToUpdate) {
        // Check if the target UDF already has the desired value
        const writeUdf = device.udfs.find(udf => udf.name === WRITE_UDF_NAME);
        if (writeUdf && writeUdf.value === WRITE_UDF_VALUE) {
            console.log(`Device ${device.uid} (${device.hostname}) already has UDF "${WRITE_UDF_NAME}" set to "${WRITE_UDF_VALUE}". Skipping.`);
            continue;
        }
        await updateDeviceUdf(apiClient, device.uid, WRITE_UDF_NAME, WRITE_UDF_VALUE);
    }

    console.log('UDF reset process finished.');
}

run().catch(error => {
    console.error('An unexpected error occurred:', error.message);
});
