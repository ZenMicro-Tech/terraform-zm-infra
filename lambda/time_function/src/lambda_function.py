import json
import logging
import datetime
from datetime import timezone, timedelta

# Configure logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

def get_current_time():
    """
    Get the current time in various formats and timezones.
    
    Returns:
        dict: Current time information in different formats
    """
    # Get current UTC time
    utc_now = datetime.datetime.now(timezone.utc)
    
    # Define standard timezone offsets
    timezone_offsets = {
        "UTC": timezone.utc,
        "US/Eastern": timezone(timedelta(hours=-5)),  # EST, adjust for EDT if needed
        "US/Central": timezone(timedelta(hours=-6)),  # CST, adjust for CDT if needed
        "US/Pacific": timezone(timedelta(hours=-8)),  # PST, adjust for PDT if needed
        "Europe/London": timezone(timedelta(hours=0))  # GMT/BST
    }
    
    # Account for DST (simplified approach)
    now = datetime.datetime.now()
    # Check if it's Daylight Saving Time in the US (approximate)
    if 3 <= now.month <= 11:  # March to November
        timezone_offsets["US/Eastern"] = timezone(timedelta(hours=-4))  # EDT
        timezone_offsets["US/Central"] = timezone(timedelta(hours=-5))  # CDT
        timezone_offsets["US/Pacific"] = timezone(timedelta(hours=-7))  # PDT
        # UK DST (approximate)
        if 3 <= now.month <= 10:  # March to October
            timezone_offsets["Europe/London"] = timezone(timedelta(hours=1))  # BST
            
    # Get time in common timezones
    tz_times = {
        tz_name: utc_now.astimezone(tz_offset)
        for tz_name, tz_offset in timezone_offsets.items()
    }
    
    # Format the times
    time_info = {
        "utc": {
            "iso8601": utc_now.isoformat(),
            "rfc2822": utc_now.strftime("%a, %d %b %Y %H:%M:%S %z"),
            "timestamp": int(utc_now.timestamp())
        },
        "timezones": {}
    }
    
    for tz_name, tz_time in tz_times.items():
        time_info["timezones"][tz_name] = {
            "iso8601": tz_time.isoformat(),
            "formatted": tz_time.strftime("%Y-%m-%d %H:%M:%S %z"),  # Using %z instead of %Z for timezone
            "date": tz_time.strftime("%Y-%m-%d"),
            "time": tz_time.strftime("%H:%M:%S")
        }
    
    return time_info

def lambda_handler(event, context):
    """
    Lambda function handler for getting time information.
    
    Args:
        event: The event data
        context: Lambda runtime context
        
    Returns:
        dict: Time information in various formats
    """
    logger.info("Time event received: %s", json.dumps(event))
    logger.info("Lambda context: %s", str(vars(context)))
    
    try:
        # Get timezone if specified
        timezone = None
        if 'function' in event and 'parameters' in event:  # Function schema format
            parameters = event.get('parameters', [])
            for param in parameters:
                if param.get('name', '') == 'timezone':
                    timezone = param.get('value', '')
        elif 'queryStringParameters' in event:  # API Gateway format
            timezone = event.get('queryStringParameters', {}).get('timezone')
        
        # Get time information
        time_info = get_current_time()
        
        # If specific timezone was requested, add it if not already included
        # We'll handle a limited set of common timezone requests by offset
        if timezone and timezone not in time_info['timezones']:
            try:
                # Simple mapping for some common timezone strings to UTC offsets
                timezone_mapping = {
                    "America/New_York": -5,  # EST
                    "America/Chicago": -6,  # CST
                    "America/Denver": -7,   # MST
                    "America/Los_Angeles": -8,  # PST
                    "America/Anchorage": -9,   # AKST
                    "America/Honolulu": -10,   # HST
                    "America/Phoenix": -7,     # MST (no DST)
                    "Europe/Paris": 1,        # CET
                    "Europe/Berlin": 1,       # CET
                    "Europe/Rome": 1,         # CET
                    "Europe/Madrid": 1,       # CET
                    "Asia/Tokyo": 9,          # JST
                    "Asia/Shanghai": 8,       # CST (China)
                    "Asia/Kolkata": 5.5,      # IST
                    "Australia/Sydney": 10,   # AEST
                    # Add more as needed
                }
                
                # Adjust for DST in locations that observe it (simplified approach)
                now = datetime.datetime.now()
                if 3 <= now.month <= 11:  # March to November (approximate DST period)
                    dst_locations = ["America/New_York", "America/Chicago", "America/Denver", "America/Los_Angeles"]
                    if timezone in dst_locations:
                        timezone_mapping[timezone] += 1  # Add 1 hour for DST
                    
                    if 3 <= now.month <= 10:  # European DST
                        eu_locations = ["Europe/Paris", "Europe/Berlin", "Europe/Rome", "Europe/Madrid"]
                        if timezone in eu_locations:
                            timezone_mapping[timezone] += 1  # Add 1 hour for DST
                
                # If timezone is in our mapping, create a timezone object
                if timezone in timezone_mapping:
                    hours = int(timezone_mapping[timezone])
                    minutes = int((timezone_mapping[timezone] - hours) * 60)
                    tz_offset = timezone(timedelta(hours=hours, minutes=minutes))
                    tz_time = datetime.datetime.now(timezone.utc).astimezone(tz_offset)
                    
                    time_info['timezones'][timezone] = {
                        "iso8601": tz_time.isoformat(),
                        "formatted": tz_time.strftime("%Y-%m-%d %H:%M:%S %z"),
                        "date": tz_time.strftime("%Y-%m-%d"),
                        "time": tz_time.strftime("%H:%M:%S")
                    }
                else:
                    logger.warning(f"Unknown timezone: {timezone}")
            except Exception as e:
                logger.warning(f"Error processing timezone {timezone}: {str(e)}")
        
        # Return the time information based on the event format
        if 'function' in event:  # Bedrock Agent function schema format
            # For function schema, the response format must be exactly as Bedrock requires
            # Format the time information as a JSON string
            current_time_str = time_info['utc']['iso8601']
            tz_display = 'UTC'
            
            # If a specific timezone was requested and available, use it
            if timezone and timezone in time_info['timezones']:
                current_time_str = time_info['timezones'][timezone]['iso8601']
                tz_display = timezone
            
            # Format the time information response
            time_result = {
                'currentTime': current_time_str,
                'timezone': tz_display,
                'utc': time_info['utc'],
                'timezones': time_info['timezones']
            }
            
            # Return in the exact format required by Bedrock agent with function schema
            return {
                'messageVersion': '1.0',
                'response': {
                    'actionGroup': event.get('actionGroup', 'TimeActions'),
                    'function': event.get('function', 'getCurrentTime'),
                    'functionResponse': {
                        'responseBody': {
                            'TEXT': {
                                'body': json.dumps(time_result)
                            }
                        }
                    }
                },
                'sessionAttributes': event.get('sessionAttributes', {}),
                'promptSessionAttributes': event.get('promptSessionAttributes', {})
            }
        else:  # API Gateway format or direct invocation
            response = {
                'statusCode': 200,
                'body': json.dumps(time_info),
                'headers': {
                    'Content-Type': 'application/json',
                    'Access-Control-Allow-Origin': '*'
                }
            }
        
        logger.info("Returning time response")
        return response
        
    except Exception as e:
        logger.error(f"Error processing time request: {str(e)}")
        
        # Format error response based on event type
        if 'function' in event:  # Bedrock Agent function schema format
            error_response = {
                'messageVersion': '1.0',
                'response': f"Error getting time information: {str(e)}",
                'sessionAttributes': event.get('sessionAttributes', {}),
                'promptSessionAttributes': event.get('promptSessionAttributes', {})
            }
        else:  # API Gateway format or direct invocation
            error_response = {
                'statusCode': 500,
                'body': json.dumps({'error': str(e)}),
                'headers': {
                    'Content-Type': 'application/json',
                    'Access-Control-Allow-Origin': '*'
                }
            }
        
        return error_response
