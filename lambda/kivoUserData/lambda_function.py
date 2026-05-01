import json
import boto3
from boto3.dynamodb.conditions import Key, Attr
from decimal import Decimal

# ── AWS clients ────────────────────────────────────────────────────────────────
dynamodb = boto3.resource('dynamodb', region_name='ap-southeast-2')
cognito  = boto3.client('cognito-idp', region_name='ap-southeast-2')

# ── Constants ──────────────────────────────────────────────────────────────────
USER_POOL_ID  = 'ap-southeast-2_Mk17N9IF5'
DEFAULT_TABLE = dynamodb.Table('kivo-capture-user-data')

# ── Helpers ────────────────────────────────────────────────────────────────────
def decimal_default(obj):
    """JSON serialiser: converts Decimal → int or float."""
    if isinstance(obj, Decimal):
        return int(obj) if obj % 1 == 0 else float(obj)
    raise TypeError

def ok(body):
    return {
        'statusCode': 200,
        'headers': _cors(),
        'body': json.dumps(body, default=decimal_default),
    }

def err(status, message):
    return {
        'statusCode': status,
        'headers': _cors(),
        'body': json.dumps({'message': message}),
    }

def _cors():
    return {
        'Access-Control-Allow-Origin':  '*',
        'Access-Control-Allow-Headers': 'Content-Type,Authorization',
        'Access-Control-Allow-Methods': 'OPTIONS,POST,GET',
    }

# ── Handler ────────────────────────────────────────────────────────────────────
def lambda_handler(event, context):
    # Pre-flight CORS
    if event.get('httpMethod') == 'OPTIONS':
        return {'statusCode': 200, 'headers': _cors(), 'body': ''}

    try:
        body = json.loads(event.get('body') or '{}')
    except (json.JSONDecodeError, TypeError):
        body = event  # allow direct invocation with a plain dict

    action  = body.get('action', '')
    user_id = body.get('userID', '').strip()

    # ── getAllUser ─────────────────────────────────────────────────────────────
    if action == 'getAllUser':
        response = DEFAULT_TABLE.scan()
        return ok({'items': response.get('Items', [])})

    # ── fromUpdate ────────────────────────────────────────────────────────────
    if action == 'fromUpdate':
        if not user_id:
            return err(400, 'userID is required')

        update_expr = []
        expr_names  = {}
        expr_values = {}

        field_map = {
            'userFirstName':       body.get('userFirstName'),
            'userLastName':        body.get('userLastName'),
            'userSex':             body.get('userSex'),
            'userSport':           body.get('userSport'),
            'userClub':            body.get('userClub'),
            'userTeam':            body.get('userTeam'),
            'userSpecialty':       body.get('userSpecialty'),
            'userPermissionLevel': body.get('userPermissionLevel'),
        }

        for k, v in field_map.items():
            if v is not None:
                safe = f'#{k}'
                expr_names[safe]     = k
                expr_values[f':{k}'] = v
                update_expr.append(f'{safe} = :{k}')

        if not update_expr:
            return err(400, 'No fields to update')

        DEFAULT_TABLE.update_item(
            Key={'userDataId': user_id},
            UpdateExpression='SET ' + ', '.join(update_expr),
            ExpressionAttributeNames=expr_names,
            ExpressionAttributeValues=expr_values,
        )
        return ok({'message': 'User updated successfully'})

    # ── adminSetPassword ───────────────────────────────────────────────────────
    if action == 'adminSetPassword':
        new_password = body.get('newPassword', '').strip()
        permanent    = body.get('permanent', True)

        if not user_id or not new_password:
            return err(400, 'userID and newPassword are required')

        cognito.admin_set_user_password(
            UserPoolId=USER_POOL_ID,
            Username=user_id,
            Password=new_password,
            Permanent=bool(permanent),
        )

        msg = (
            'Password updated successfully (permanent).'
            if permanent
            else 'Temporary password set — user must reset on next login.'
        )
        return ok({'message': msg})

    # ── updateEmail ────────────────────────────────────────────────────────────
    if action == 'updateEmail':
        new_email = body.get('userEmail', '').strip()

        if not user_id or not new_email:
            return err(400, 'userID and userEmail are required')

        cognito.admin_update_user_attributes(
            UserPoolId=USER_POOL_ID,
            Username=user_id,
            UserAttributes=[
                {'Name': 'email',          'Value': new_email},
                {'Name': 'email_verified', 'Value': 'true'},
            ],
        )

        DEFAULT_TABLE.update_item(
            Key={'userDataId': user_id},
            UpdateExpression='SET userEmail = :e',
            ExpressionAttributeValues={':e': new_email},
        )

        return ok({'message': f'Email updated to {new_email}'})

    # ── getUserData ────────────────────────────────────────────────────────────
    if action == 'getUserData':
        if not user_id:
            return err(400, 'userID is required')

        response = DEFAULT_TABLE.get_item(Key={'userDataId': user_id})
        item = response.get('Item')

        if not item:
            return err(404, f'User {user_id} not found')

        # Return the item directly (flat object) — matches what all Flutter callers expect
        return ok(item)

    # ── unknown action ─────────────────────────────────────────────────────────
    return err(400, f'Unknown action: {action}')
